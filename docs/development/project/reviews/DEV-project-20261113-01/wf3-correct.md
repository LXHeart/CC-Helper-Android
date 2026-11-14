# WF3 盲审 · 正确性维度（挑得细）

- cycle-id：DEV-project-20261113-01
- 输入基线：git commit `6c9f632`（HEAD，`.git/logs/HEAD` 核对；工作区干净采自主理人简报，本席无 git 命令工具未自跑 status）
- 审查范围：②周期全部生产改动（`1a00e72..6c9f632` 中 miniprogram/ 与 tools/ 的 11 个生产提交：T-project-001/002/003/004、T-kit-001、T-expiry-001、T-ledger-001、T-todo-001、T-weight-001、T-project-005/006、QA批2 修复轮 2484ae8）
- 方式：只读代码 + 需求/任务/测试证据；grep 定位后按段读；未运行任何服务与重型命令（六闸全绿证采信，本席代码级审查）
- 报告人：挑得细（正确性审查员，WF3 三审之一）

## 一、红线逐条结论

| 红线 | 结论 | 证据 |
|---|---|---|
| D-205 expiry 页无自绘跨模块入口 | 守住 | `pages/{home,add,detail,alert,category}/*.wxml` grep `overview\|总览\|工具箱\|tools` 仅注释命中（home/index.wxml:17/158 为注释）；ledger/todo/weight 生产代码同样零自绘总览/跨模块入口 |
| D-211 到期计算/阈值/免打扰/ack/handled 不变 | 守住（静态+闸门证据） | 阈值闭集 storage.js:58（THRESHOLD_SET）；ack=ackAt（alert/index.js:183）、handled=handledAt（alerts.js:81-95）、免打扰不提前写 handledAt（alerts.js:87/106-108，CR-008 口径）与需求一致；qa-batch0:39 记录 T-001 diff 仅 storage.js 白名单+migrate，计算层未动；core.js 逐字节闸门（minicheck A2）+ 变异 661/661 全绿佐证。**未做逐行 diff（无 git 工具），按当前版本静态语义核对** |
| D-213 全仓无 tabBar 机制 | 守住 | `app.json`（全文 50 行）无 `tabBar`/`custom` 字段、`pages[0]=pages/overview/index`；`miniprogram/` grep `switchTab\|getTabBar` 零命中；custom-tab-bar/index.js:4-8 退化为 home 显式引入的普通组件（architecture.md §3.2 方案 A 权威口径）。备注：decisions.md:308「custom-tab-bar 组件随之退役删除」与 architecture §3.2/任务书 T-project-003:20/实现（组件保留）表述不一致，属决策表文字瑕疵，非生产缺陷 |
| D-214 信封键名生产形 | 守住 | 唯一构造器 `utils/todo.js:727-738` exportTasksPayload → `{version, updatedAt, tasks[, exportedAt]}`；独立导出带 exportedAt=Date.now()（pages/todo/export.js:127-130）；组合备份 `todo` 键=同构副本、updatedAt 取存储原值、导出时刻只在顶层 exportedAt（storage.js:642-679）；空态 updatedAt=0（未知）与 emptyEnvelope 口径一致（todo-store.js:99-105） |
| D-182 九条 | 守住（抽查 5 条） | weight.js 无 morning/fasting/waist/bodyFat/目标提醒（grep 零命中）；同日多条不合并（stats.js 同日两点，AC-10 实现在位）；三单位换算整数化写死（weight.js:127-137）；「瘦了么」命名沿用（i18n/index.js:695/groupWeight:1173）；一天多条以条数计（weight.ma7 与 canonicalOrder）。语音两条（流程门槛/抽不准留空）未逐条验（voice.js 未读），见未覆盖 |
| D-164 取整四舍五入 0.1kg | 守住 | weight.js:173-175：`rounded = p.decimals > 1` 才 `Math.round(grams/100)*100`；推演 67.55kg→67550g→67600g=67.6 ✓、67.54→67500g=67.5 ✓；无小数输入不取整（与注释 F-02-AC-05 口径一致） |

## 二、AC 抽查表

| AC/口径 | 期望 | 实现 | 判定 |
|---|---|---|---|
| F-01-AC-11 | 编辑/删除致空后留首页、摘要保持、筛选空态+出口 | home/index.js:245-251 emptyKind="filtered"、:288 filterText 摘要仍渲染 | PASS |
| F-01-AC-12 | 删分类→筛选修正全部、lastCategory 清 null、有说明 | category/index.js:171-179 清 lastCategory/lastShelfByCat；home/index.js:205-209 对账修正+316-321 一次性 toast | PASS |
| F-03-AC-03 | 编辑保存回同 id 详情，再返回原来源 | add/index.js:1366-1369 backToDetail（:74-81 栈内匹配 itemId 则 navigateBack delta，否则 reLaunch detail?id） | PASS |
| F-06-AC-06 | 队列空+有已停止→如实说明，不写「都有效」 | alert/index.js:121-134 muted 空态；i18n/index.js:1293「没有需要提醒的物品（{n} 件已停止提醒，可在下方恢复）」 | PASS |
| D-201 三情形 | 原月保留+类型空态；相邻月越界真禁用；「查看有账月份」显式恢复保类型 | ledger/stats.js:203-220（monthKey 不被 render 重置）、:217-218 canPrev/canNext、:220 needsRecovery、:451-498 越界 toast+onViewHasMonth 保 type、wxml:30-46 off 态+恢复出口 | PASS |
| 备注弹窗五情形（F-02-AC-22/23/14） | 起稿=表单值；超 50 截断提示；确定才写表单；确定空=清备注；取消/遮罩原值不动 | ledger/add.js:537-541（每次打开从表单起稿）、:563-571（截断+toast）、:578-588（确定只写表单+空清）、:594-597+wxml:116（遮罩=onCancelNote） | PASS（💭R-7 计数口径） |
| F-02-AC-20 | 编辑保存回同 id 详情、取消回原详情、详情返回恢复筛选 | ledger/add.js:745 navigateBack 回 detail（detail.js:93-98 onShow 重读新值）；取消走 backHome/goBack 同栈 | PASS |
| F-07-AC-10（含修复轮下沉） | 清空成功后记录/草稿/识别/撤销全清、新增空表；取消/失败全保留 | settings/index.js:258-274（取消不动、失败不清、成功才 invalidateSessionState）；todo-store.js:62-96 草稿表下沉（栈外可清）；add.js:156-168 invalidateSessionState（clearDrafts+saved=true 防回写）；index.js:176-186（撤销清）；capture.js:227-234、export.js:240-242 各自完整；onClearDone 第三链路 dropUndoIfGone（index.js:609-642） | PASS（除 R-1 的 expiry/ledger 侧） |
| D-207 | 保存按钮与新建按钮居中 | todo/add.wxss:104 `margin:0 auto; width:100%`；index.wxml:127-135 td-add-btn；QA批2 390 实测左右留白 103px 相等采信 | PASS |
| F-04 MA7（修复轮） | 全记录口径、不足 2 不显示、横虚线+图例、不冒称移动平均 | weight/stats.js:246-247（weight.ma7 全记录）、:320 drawMa=hasMa&&pts>=2、:322-323 图例、:254-256 **Y 轴 min/max 含 m7**（参考线不出画布，主理人提示的关联风险已处理）、:420-431 setLineDash([4,3]) chart-art 色、CSS px 不乘 dpr | PASS |
| 目标草稿隔离（weight F-05） | 草稿不被 render 冲掉、切单位换算不静默改含义 | weight/settings.js:96-105 targetDirty 优先、:171-182 convertTargetDraft | PASS |
| settings focus 直达+来源返回 | ?focus= 未知落默认不报错；子页返回同组 | settings/index.js:61-64/119-122 normalizeGroup、:127-136 onShow 不重置 focus、:283-292 子页入口先记 focus | PASS |
| 清空范围如实 | 两级清空范围/文案分开、失败不谎报 | settings/index.js:249-275（todoClearBody=真实 n）、:498-536（clearAll 按 mainDeleted/failures 如实分流，部分失败不显示完成态）；storage.js:572-634（附属键+todo 键逐个等待真实结果） | PASS（除 R-2/R-3） |
| schema v4→v5 | 迁移正确、幂等、零写盘、降级可读 | storage.js:286-289 `v<5` 删 defaultTool+置 5（幂等）；load 白名单（:147-173）本就不透传 defaultTool，v4 库读入即 14 键；qa-batch0 M1~M8 复跑 8/8 采信 | PASS |
| BUG-QA2-1 | 连续录入保存即通知首页 | add/index.js:1341-1348 连续分支先 notifyHomeSaved(item.id) 再 return；总览路径不交接的语义注释在案（:89-90，reLaunch 后首页为全新实例、默认 all/all 筛选，新物品必可见——home/index.js:96-97 筛选为页面级不持久化，推演成立） | PASS（💭R-4） |
| BUG-QA2-2 | 草稿下沉、栈外可清 | 见 F-07-AC-10 行 | PASS（R-1 为 expiry/ledger 同类遗漏） |
| BUG-QA2-4 | MA7 虚线+图例 | 见 F-04 MA7 行 | PASS |

## 三、问题清单（分级）

### REVISE（必须修，阻塞交接）

**R-1 🔴 全量清空后 expiry/ledger 表单草稿不失效（四模块口径只做了两模块）**
- 位置：`pages/add/index.js`（expiry 新增页）、`pages/ledger/add.js`、`pages/ledger/capture.js` 均无 `invalidateSessionState` 实现（全仓 grep 证实：仅 settings+todo×5+weight×6 有）；`pages/settings/index.js:574-584` 遍历页面栈调用，未实现即跳过（:556 注释自认「还没实现时跳过」）；`pages/ledger/settings.js:85-111` 模块级「清空账目」只做 `d.ledgerEntries=[]`。
- 现象：①App 级全量清空成功后返回栈内的 expiry/ledger 新增页，旧表单（物品名/金额/分类）原样残留；②ledger 模块级「清空账目」成功后，「账目表单/识别临时态」同样不失效（ledgerVoiceFill 仅在 App 级链路由 settings/index.js:563 清）。
- 依据：expiry F-07:141「全量清空……使**四模块**旧详情、**表单草稿**、识别临时结果和迟到回调失效」；F-07-AC-14「旧详情/草稿/回调不复活」；ledger F-06:28「成功清空只清本模块记录**及账目表单/详情/识别临时态**」。同类先例 BUG-QA2-2（todo 草稿残留）已按 P2 阻塞修复；修复轮「11 同类点排查」口径未覆盖 expiry/ledger 的栈内表单（其草稿是页面实例级、无跨栈 DRAFTS 表，但栈内失效同样被上述条款要求）。可达路径真实存在：F-02-AC-21「去设置保活」正是让 add 页带表单停在栈内的特性。
- 缓解事实（如实）：残留表单不自动落库，用户主动保存写入的是清空后的新库，不复活旧数据；expiry home/alert/detail 与 ledger index/stats/detail 靠 onShow 重读自然进空态/notFound 态（ledger/detail.js:93-123），失效缺口收敛在表单与识别临时态。
- 建议方向：expiry add、ledger add/capture 补 `invalidateSessionState`（清表单/识别交接/formVersion，参照 weight/add.js:589-600 与 todo/add.js:156-168 现成范式）；ledger 模块级清空成功后同样挂接失效入口。

**R-2 🟡 「清空待办」空库执行会谎报失败（幂等复查口径不一 + 无 0 条禁用）**
- 位置：`pages/settings/index.wxml:115-118`（清空按钮无 0 条禁用，对比 ledger F-06-AC-08 的禁用实现 ledger/settings.js:90）；`utils/todo-store.js:322-335` `clear()` 的 fail 分支直接 resolve(false)，无 `keyStillExists` 复查。
- 现象：本机 0 条待办（或刚清空成功后再点一次）→ 确认 → `wx.removeStorage` 对不存在的键在部分平台/桩下走 fail（data not found）→ toast「清空失败」——目标已达成却报失败，违反「界面不许说谎」（F-07-AC-07 同源铁律）并诱导无意义重试。
- 依据：同一键的删除在 `storage.js:619-628`（clearAll 链路）已按「复查不在=幂等成功」处理且注释明说「清一台本来就没有待办的设备不算失败」——同一语义两处口径相反。
- 建议方向：`clear()` 复用 keyStillExists 复查，或入口按钮按 `todoTotal===0` 禁用（二选一即可闭环）。

### SUGGEST（建议）

**R-3 🟡 全量清空「部分失败」分支不失效会话态**
- 位置：`pages/settings/index.js:517-526`（部分失败分支只在全部成功分支 :529 调 invalidateSessionState）。
- 现象：主库与待办键均已删、仅附属键（如密钥）残留时进入部分失败分支，草稿/临时态保留至用户重试成功；用户不重试则已删模块的会话态残留，与 R-1 叠加。
- 依据：F-07-AC-14 前提是「确认成功」，字面不违；但「主库已清」的现实与界面态不一致。建议主键删除成功（mainDeleted=true）即失效会话态，重试幂等不受影响。

### 提示（💭，不要求本轮处理）

- **R-4** 连续录入多件时 `savedItemId` last-write-wins，「完成」回首页仅最后一件获得「刚保存未显示」提示机会（add/index.js:1348 覆盖式赋值）；F-02-AC-25 为单件语义、原型同口径，多件属边界提示。
- **R-5** home「查看刚保存的物品」返回后提示条不消失（savedItemId 不清，onTapSaved home/index.js:434-438）；AC 未规定消失时机。
- **R-6** todo「清除已完成」未清已删 done 条目的编辑草稿格子（F-07:64「清对应已删对象的编辑/详情/撤销上下文」；撤销已由 dropUndoIfGone 覆盖 index.js:621-642）——已删条目无再进编辑页路径，草稿为不可达死数据，无用户可见后果。
- **R-7** 备注 50 字上限按 JS `length`（UTF-16 code unit）计（ledger/add.js:565 / todo TODO_NOTE_MAX 同口径）：emoji 代理对计 2，截断可能落在代理对中间；F-02-AC-14「50 个 Unicode 字符」若按码点口径则有偏差，建议需求侧澄清口径。

## 四、未覆盖范围（如实）

- 运行态验证：全部结论为静态代码级审查；六闸/npm test 678/678、变异 661/661、QA 批0/1/2 与修复轮证据采信，本席未重跑（npm test 允许一次，按资源纪律与证据充分性未执行）。
- 无 git diff 工具：D-211/D-182「语义不变」基于当前版本（6c9f632）静态核对 + 闸门/测试证据间接佐证，未逐行对比基线 1a00e72。
- 语音链路细节：weight/voice.js、ledger/capture.js、todo/capture.js 的识别流程与「抽不准留空」未逐条走查（D-182 语音两条未逐条验）；invalidateSessionState 行为已抽查 capture（todo 侧）。
- kit 模块（T-kit-001 声明零功能改动）、wxss 视觉/热区、i18n 全量文案、tools/ 闸门脚本逻辑、原型对照：不在本维度抽查面内。
- R-2 的平台行为（removeStorage 对不存在键是否走 fail）未真机验证，按 storage.js 既有防御注释与同项目两处口径矛盾立据。

## 总结论

**正确性维度：REVISE**（红线六条全守住；AC 抽查 16 项 15 PASS；必修 2 项：R-1 全量清空表单草稿失效缺口〔expiry/ledger〕、R-2 清空待办空库谎报失败口径；另有建议 1、提示 4）。
