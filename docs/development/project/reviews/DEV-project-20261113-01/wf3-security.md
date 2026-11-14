# WF3 安全合规审查报告（守得牢）

- cycle-id：DEV-project-20261113-01
- 审查基线：git commit `6c9f632`（工作区干净，未发现污染/版本漂移）
- 审查范围：`git log 1a00e72..6c9f632` 中 `miniprogram/` 全部生产改动（28 commit · 109 文件 · +8011/−3036）
- 审查方式：静态代码审查（只读），盲审独立作业；本报告只写本席文件，未改动任何生产/工具/需求文件
- 引用格式：`6c9f632` 基线下的 file:line；对照旧基线以 `1a00e72` 标注

---

## ① 六节逐项结论

### 1. 隐私与授权 —— 合规

| 项 | 结论 | 证据 |
| --- | --- | --- |
| 导出即隐私同意按钮（DoD 52 v1.0 方案 A）在 T-004 重写后原样保留 | 合规 | `pages/settings/index.wxml:171-172`：`<button id="agree-btn" open-type="agreePrivacyAuthorization" bindagreeprivacyauthorization="onAgreePrivacy" bindtap="onExport">`；与旧基线 `1a00e72:pages/settings/index.wxml:51-56` 同构迁移。`onAgreePrivacy` 只记录不重复导出（`settings/index.js:493-497`）；disagree → 可读提示（`:499-503`） |
| 剪贴板前置 `wx.requirePrivacyAuthorize` | 合规 | 设置中心 `settings/index.js:443-449`（success 才 copyExport，reject 有提示不静默）；待办导出 `todo/export.js:160-175`。基础库过低 catch 分支回退直连复制但保留失败提示（`export.js:176-179`）——见②节 S-2 注 |
| `wx.openSetting` 全部用户点击触发 | 合规 | `weight/voice.js:358-373`（弹窗确认回调；D-168 注释 `:334`）；`todo/capture.js:284-288`（按钮）+ `:313-328`（弹窗确认回调）；`ledger/capture.js:586-600`（弹窗确认回调 · LP-02 已标注真机待验）；`pages/add/index.js:560-566`（showModal confirm 回调） |
| 无静默授权 | 合规 | 全仓 4 处 `wx.authorize`（`add/index.js:552`、`ledger/capture.js:342`、`todo/capture.js:296`、`weight/voice.js:316`）均在 bindtap 录音链路；各页 onLoad/onShow（如 `weight/voice.js:176/235`）无授权调用 |
| 不反复弹权限框 | 合规 | `weight/voice.js:300-307`：未配密钥不申请麦克风；`recordDenied` 后直接走三件套不再 `authorize`；去设置成功后仅当 `authSetting["scope.record"]` 为真才解除置灰（`:364-370`） |

### 2. 密钥与数据出口 —— 合规

| 项 | 结论 | 证据 |
| --- | --- | --- |
| 识别密钥结构上进不了导出 | 合规 | `utils/ai.js:75-76`：KEY_STORAGE=`"shelf-life-manager-v1_aikey"` 独立键「不并进 DB → 结构上就进不了导出」；`core.js:300` exportPayload 11 键清单（schemaVersion/exportedAt/threshold/notify/dnd/analytics/categories/items/weights/weightSettings/ledgerEntries）无密钥字段 |
| `exportBackup()` 12 键内容 | 合规 | `utils/storage.js:656-683`：L1 11 键 + 顶层 `todo` 同构信封；待办读盘失败 → `ok:false` 失败退出，**不以空数组冒充完整备份**（`:660-664`）；合法空态如实（todoState="empty"） |
| `exportTasksPayload` 信封不泄敏感字段 | 合规 | `utils/todo.js:727-740`：仅 version/updatedAt/tasks(+exportedAt)；F-07-AC-08 不含识别密钥/默认工具/其他工具数据（注释 `:747-748`） |
| 密钥不进日志/console | 合规 | `ai.js` 全文件无 console 打 key；全仓 console.warn 只打 errMsg/键名/状态码（`storage.js:130/226/375/454/462/501/662/670`、`todo-store.js:310/329`）；掩码显示 `"sk-••••••"+后4位`（`ai.js:104-105`）；输入存页面实例草稿不 setData 回显（`settings/index.js:347-351`） |
| 剪贴板写入仅在用户显式动作后 | 合规 | 两处导出均 tap → 隐私授权 → 写剪贴板；todo 埋点只报 count 不报标题/备注/到期日（`todo/export.js:170-172`） |
| 文件导出无路径拼接风险 | 合规 | `todo/export.js:253-259` exportPath = `wx.env.USER_DATA_PATH + "/todo-export-" + Date.now() + ".json"`（无用户输入）；`SHARE_NAME="todo.json"`（`:35`） |

### 3. 存储与清空 —— 合规

| 项 | 结论 | 证据 |
| --- | --- | --- |
| `clearAll` 范围与提示文案一致 | 合规 | `storage.js:572-632`：主键 → 内存重置（含 weights/weightSettings/ledgerEntries，`:612-620` 注释明记「漏了=隐私承诺的漏洞」）→ 附属键 PREFS/CORRUPTED/ai.KEY_STORAGE 逐个等真实结果 → `todoStore.clear()`。确认框文案（`i18n/index.js:568`）逐项对应四个模块+密钥+会话草稿语音临时结果 |
| 失败态如实（不谎报已清） | 合规 | `settings/index.js:520-531`：mainDeleted=false 只报失败不弹完成；failures 非空 → **不显示完成状态**、toast.clearPartial「部分未能清除」+失败明细（wxml `:28-31`）；`failureLabel` 只给键名绝不给数据/密钥（`:535-543`） |
| `clearDrafts()` 无越权清除 | 合规 | `todo-store.js:62` DRAFTS 为模块级内存 `Object.create(null)`；`:94-96` 仅删内存草稿键，不动存储任务数据。清空链挂接（`settings/index.js:563` + `todo/index.js:176-184` invalidateSessionState）只作废会话态 |
| 交接临时态作废 | 合规 | `settings/index.js:555-566`：`globalData.todoVoiceFill/ledgerVoiceFill/todoLocate` 置空（含 BUG-QA2-2 同类点 todoLocate）+ `weightHandoff.takePending()`；逐页 invalidateSessionState 容错不抛错（`:567-577`） |
| 损坏数据处理不静默覆盖 | 合规 | `storage.js:223-236` writeCorruptedCopy 先存原始损坏内容再重置；`:213-221` 副本写排进统一写队列（CR-002），与 clearAll 删副本操作不交叉——否则「已报告全部清除的设备上残留含用户数据的副本」（注释原文）；重置新库恒 14 键（`:190-208`） |
| 模块级清空范围精确 | 合规 | `ledger/settings.js:85-115`：只清 ledgerEntries、空态禁用不假装清过、落盘失败不报成功；文案「只清空账目，保质期管家的数据不受影响」（`i18n/ledger-data.js:656`）与实现一致 |

### 4. 输入与注入面 —— 合规

| 项 | 结论 | 证据 |
| --- | --- | --- |
| i18n 插值（{n}/{type} 等）无用户可控注入 | 合规 | `i18n/index.js` fmt：`{(\w+)}` → `String(vars[k])` 纯字符串替换，无 eval/HTML 拼接；插值结果全部经 WXML 文本节点渲染（平台自动转义）。用户可控值（如分类名 `ledger/capture.js:75-76`）只落 setData→文本节点 |
| XSS 面 | 合规 | 变更页范围 grep `rich-text/innerHTML/escapeHTML` 零命中，无 web-view；旧基线已有 escapeHTML 仅在未改动的 kit 工具内 |
| 文件导出名/路径 | 合规 | 见第 2 节；无用户输入进路径 |
| 入口参数白名单 | 合规 | `?focus=` 经 normalizeGroup，未知值落默认分组不报错（`settings/index.js:281-284`）；`onTapThreshold` 校验 THRESHOLD_SET（`:390-392`） |
| 埋点值域防注入 | 合规 | `utils/track.js:8-16` 上报字段白名单硬约束（禁用户自填字符串）+ 逐事件白名单直接丢弃（`:74-77`）；未登记事件名不发 |

### 5. 平台合规抽查 —— 合规

| 项 | 结论 | 证据 |
| --- | --- | --- |
| 热区 ≥44px（新增控件抽查） | 合规 | 设置中心：`.row/.row.tap` min-height 52px（`settings/index.wxss:8/11`）、分组 `.chip` min-height 44px（`app.wxss:170-172`）、`.unit` 44px（`:37`）、阈值钮/密钥输入 44px（`settings/index.wxss:44/50`）；总览：卡片/快捷/抽屉行 44px+（`overview/index.wxss:9/70/85/129`）；瘦了么统计 `.range` 44px（`weight/stats.wxss:8`）、MA7 图例为纯展示无 bindtap（不构成触达面）；记账统计各行 44px（`ledger/stats.wxss:20/52/59/85/121/135`）；全局 btn-primary 56px / btn-ghost 44px（`app.wxss:124/151`） |
| 表单无自动触发敏感 API | 合规 | `wx.chooseMedia`（`add/index.js:820`、`ledger/capture.js:568`）均在按钮 bindtap 链且拍照/OCR 有 aiEnabled 前置检查；onLoad/onShow 无敏感 API |
| 无未声明权限调用 | 合规 | diff 新增 wx API 全集：navigateTo/showToast/openSetting/createSelectorQuery/pageScrollTo/reLaunch/showModal/redirectTo/shareFileMessage/env/authorize/setStorageSync/setStorage/setClipboardData——均为既有声明链路内的 API；无 getLocation/getUserProfile/chooseAddress 等新敏感域。`wx.onNeedPrivacyAuthorization` 仅出现在「v1.0 不注册」的注释中（`settings/index.js:429`、`index.wxml:169`），实际未注册 |
| 埋点零新增（D-178） | 合规 | TRACK_ALLOWED 事件清单 `1a00e72` vs `6c9f632` diff 为空（无新增事件 id）；diff 新增 track.track 仅 2 处且均为既有事件迁移重写：data_export（settings :279→:464）、todo_export（export.js :163→:173） |

### 6. 信息如实 —— 合规（DoD 61 双层重锚后抽查）

| 项 | 结论 | 证据 |
| --- | --- | --- |
| 「暂不支持导回」口径保留 | 合规 | `i18n/index.js:1143` exportHint「目前只能导出，暂不支持导回本应用（v1.1 计划支持）——建议先复制一份留档」 |
| 清空文案不承诺可找回 | 合规 | `i18n/index.js:568` confirmClearBody「清空后不可恢复，也暂时无法从导出的文件找回」+ 全量范围逐项列出；`:1157` clearHint 同口径 |
| 备份说明不承诺恢复（记账 B3） | 合规 | `i18n/ledger-data.js:650-652` backupNote「目前只能导出，暂不支持导回本应用」 |
| 失败不提示已复制/已分享 | 合规 | `todo/export.js` copyExport fail 分支如实提示；shareFileMessage success 分支**空实现**不弹「已分享」（注释 `:230-232`：用户可能只是关掉面板）；读盘错误态不给导出出口（`export.wxml:17-21`，判据唯一 `isReadError`） |
| 空态如实 | 合规 | `export.wxml:31-33` 无待办如实说没有、不给空转按钮；设置中心区分「导出成功但里面没有待办」（`settings/index.js:467`）；weight 导出/清空指引「会一起带走/一起清空」（`weight-data.js:413/417`）与 exportBackup 含 weights 一致 |

---

## ② 问题分级

**REVISE（必须修）：0 条。**

**SUGGEST（建议）：2 条。**

- **S-1 剪贴板隐私授权覆盖面（周期外残留）**：kit 页两处 `wx.setClipboardData`（`pages/kit/calc.js:323`、`pages/kit/devtool.js:120`）无 `requirePrivacyAuthorize` 前置。①本周期 kit 仅 `kit/index.js` 1 行注释改动（`git diff --stat` 实证），属周期外既有行为，不计入本轮通过判定；②两处 fail 分支均有诚实 toast（calc:328、devtool:124），不算静默失败；③若后台《隐私保护指引》已声明「剪切板」，真机风险仅 errno 112 走如实提示。建议下一周期与 settings/todo 同款补前置，或核对指引声明。
- **S-2 低版本基础库回退路径**：`todo/export.js:176-179` catch 基础库无 `requirePrivacyAuthorize` 时直连复制。该分支下接口本身无隐私拦截语义（旧基础库），属可接受降级；但建议在真机 L3 覆盖最低支持基础库版本时确认官方对该组合的口径。

**OK：其余全部合规。**

---

## ③ 未覆盖范围（如实）

1. **未真机运行验证**：`wx.openSetting` 真机拉起、`requirePrivacyAuthorize` 真机弹窗、`shareFileMessage` 真机分享面板、`chooseMedia` 相册/相机授权实弹——静态审查不冒充真实运行（LP-02 与 QA批2 L3 项已登记归属）。
2. **未验证后台《小程序用户隐私保护指引》实际声明状态**（无后台访问能力）——代码前置与指引声明是否匹配需后台核对；本报告仅核代码侧链路。
3. **抽查而非全量**：i18n 全字典逐键（抽查插值调用点与 DoD 61 相关键）、overview/custom-tab-bar 视觉全量（仅热区抽查）、tests/* 测试代码本身（非生产面）。
4. **周期外未改动面**：kit 内页复制链路、保质期 OCR 请求（`add/index.js` 密钥经 header 出站——既有行为，本周期仅增量改动，未深查其出站端点合规，归既有审查记录）。

---

**总结论：安全合规维度 PASS（0 REVISE / 2 SUGGEST，其中 1 条为周期外残留观察）。** 已查项如上 19 项，残留风险以③节未覆盖范围为准，不构成「绝对安全」结论。

—— 安全合规审查员 守得牢（盲审独立作业 · 2026-11-15）
