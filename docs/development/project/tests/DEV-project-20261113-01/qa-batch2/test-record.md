# DEV-project-20261113-01 验证执行 qa-batch2

日期/执行人：2026-11-15 / 测得全（QA·独立验证席，盲隔离）
阶段：WF2 收口后补验（QA批2，A1~F17）
代码基线：git `4f3c565`（不提交）
需求/契约/测试版本：②周期需求 2026-11-06-3 落地版；F-04 现行版 / F-05（D-201）/ F-07 / design-tokens §5.5
环境：微信开发者工具（WeChatLib 3.18.0）+ wechatide CLI v0.3.11 + miniprogram-automator 0.13.0 connect（ws://127.0.0.1:9420，`cli auto --project miniprogram --auto-port 9420` 对已开窗项目启用）
Mock/模拟器/真机/真实外部链路边界：全部为模拟器运行态（iPhone 12/13 Pro 390×753）；无真机。原生 date picker 不可注入 → 日期字段用 `page.setData({form.date})` 驱动（保存走同一校验路径）；`wx.showModal` 真实弹窗时灵时不灵 → 确认框统一 `mp.mockWxMethod('showModal', {confirm})` 驱动（挂起真实弹窗会卡死 IDE modal 队列，须 `cli auto` 重连解锁）；删除清理用同一 mock。
选取范围及依据：主理人 qa-batch2 任务书 A1~F17（各开发席 T-expiry/ledger/todo/weight-001 与 T-004/T-005 未验项补验）
前置模块验证/视觉对照记录：qa-batch1（只采信其机械闸门结论与脚本形态，运行态全部本批重跑）；npm test 673/673、L2 18/18、变异 661/661 采信 T-006 全绿

## 逐项结果

| 任务 | TC/验证点 | 实际方法/环境 | 预期/实际 | 证据路径 | 结果 | 限制 |
|---|---|---|---|---|---|---|
| A1 | 保质期底栏＋/设置真点（automator XPath 穿透 ov-tabbar） | node automator `page.xpath('//*[@class="fab"]')` / `//*[@class="slot"]` | +→pages/add/index?from=fab 压栈、返回筛选保留；设置→settings?focus=expiry、返回保活（filterText 保留）——实际一致 | a1-run.log、a1-fab-add-page.png、a1-fab-back-filter-kept.png、a1-settings-focus-expiry.png、a1-settings-back-keepalive.png | PASS | — |
| A2 | 16 张 smoke 截图目视 | 逐张目视对照 AC/原型 | 00~15 全部结构/文案/状态正常（2 个视觉观察见观察项） | t-expiry-001/smoke-00~15.png（原路径） | PASS | — |
| A3 | 编辑保存回同 id 详情（F-03-AC-03） | 真点编辑→改 shelfVal 12→18→保存 | 栈 [home,detail] 同 id `i_mwfpc2zpyqoe`，两轮（还原 18→12）均落同 id 详情 | a3-run.log、a3-edit-saved-sameid-detail.png、a3-home-restored.png | PASS | 数据已还原 shelfVal=12 |
| A4-1 | 筛选摘要「分类 · 状态」（F-01-AC-11） | 真点统计卡+分类 chip | 摘要=「化妆品 · 已到期」 | a4-run.log、a4-filter-summary-cat-dot-status.png | PASS | — |
| A4-2 | 刚保存未显示提示条（F-02-AC-25） | 连续录入（默认配置）与非连续两路径各跑一轮 | 非连续路径提示条+「查看刚保存的物品」→详情正常；**连续录入路径保存→「完成」回首页→提示条不出现（BUG-QA2-1）** | a4-run.log、a4-saved-note-noncontinuous.png、a4-saved-not-shown-note.png | 非连续 PASS / 连续 FAIL | 见缺陷台账 |
| A4-3 | 显示已处理(N)开关前置列表标题旁（F-01-AC-13） | 结构证据 + setData 渲染态截图 | wxml:102 handled-toggle 位于 listhead(93) 与 items(114) 之间；真实业务造不出 handledAt（仅 alert 终局写入，纯牛奶 2027 年到期）→ 渲染态截图 | pages/home/index.wxml、a4-handled-toggle-position.png | PASS（位置）/ 方法受限（业务态未造） | 解除条件：造终局到期物品 |
| B5 | D-201 三情形（F-05-AC-08/13） | 造 2026-07-15 账→翻 4 月→编辑改月 11-15→返回统计 | ①停 2026-07 空态保留原月/类型、双箭头 canPrev/canNext=false；②点禁用箭头不跳月、toast「已经是最早有账的月份」；③「查看有账月份」→2026-11 且 type=expense 不变 | b5-run.log、b5-stats-2026-07-before-edit.png、b5-case1-empty-bound-arrows.png、b5-case2-disabled-prev-toast.png、b5-case3-recovered-2026-11.png | PASS | 测试账已删，基线还原 |
| B6 | stats 视觉复验 | 造 12345.67 与 100000 大额账驱动环心 | 占比卡有账渲染（环图+排行+100%）；趋势标题「近 6 个月支出/收入趋势」无 {type} 占位；环心长金额 ringAmountLong=true → 26rpx 降档无溢出（`.st-ring-c-v.long`） | b6-run.log、b6-stats-expense-ring-longamount.png、b6-stats-income-empty.png、b6-ring-long-class-26rpx.png | PASS | 测试账已删 |
| B7 | console `grep -i error` 零命中；375×812 | automator `mp.on('console')`+`mp.on('exception')` 遍历 20 页；先以 evaluate 注入 error/warn/log 验证捕获通道有效 | 全程 console total=0（error-hits=0, exceptions=0）；通道有效性由注入探针证明 | b7-console-all.jsonl、b7-exceptions.jsonl、b7-error-hits.txt | PASS（console）/ 视口 L3 | 375×812：CLI/automator 无机型切换，IDE GUI 不可自动操作 → L3 |
| C8 | 「重新开始」确认框（F-01-AC-15/16） | 真点 .td-draft-btn，mock showModal 两分支 | 草稿保留→重进显示继续条；取消分支原值不变；确认分支空表；重进无草稿残留 | c8-run.log、c8-draft-continue-banner.png、c8-restart-cancel-kept.png、c8-restart-confirm-cleared.png | PASS | — |
| C9 | 清空待办后 5 页会话态失效（F-07-AC-10/14） | 造 2 条+未保存草稿+tab 筛选+滚动 → index 设置入口 → settings?focus=todo 清空 | index 空态真实（empty=true,undo=null）；应用级语音态由 settings 直清；**栈外 add 页模块级 DRAFTS 残留：清空后新进新增页恢复旧草稿（BUG-QA2-2，违反 AC-10「新增空表」）** | c9-run.log、c9-index-after-clear.png、c9-add-after-clear.png | 栈内 PASS / 栈外 add FAIL | capture/detail/export 同类栈外残留风险一并归入 BUG-QA2-2 影响面 |
| C10 | 375×812 | 同 B7 限制 | — | — | L3 | 同 B7 |
| D11 | MA7 虚线/图例缺口判定 | 需求 F-04:37 + 原型 index.html:12382/12399（chartSVG 虚线+legendline）+ 生产 stats.js drawChart:327-387 + 运行态截图 | 生产 drawChart 仅网格/实线/点，无 setLineDash、无图例；MA7 仅数字卡（67.8 公斤+口径文案正确） | d-run.log、d11-weight-stats-canvas-no-ma7.png | **缺口成立（BUG-QA2-4）** | 结论交 WF3 |
| D12 | 首页缩略图 X 轴观察 | 生产 layoutX（index.js:88 按天序，同日错开）+ 窗口取数 trendPoints(records,30) + 原型 sparkSVG:11806（按序数等分）+ 截图 | 生产按数据实际日期范围缩放（时间保真优于原型），标题「最近 30 天」与图形范围口径有张力；F-04 未定义缩略 X 轴口径 | d12-weight-home-thumbnail.png、index.js layoutX、原型 sparkSVG | 观察项→建议需求侧裁定 | 非缺陷 |
| E13 | 设置中心 375×812 | 同视口限制；当前视口已拍 | — | f15-settings-focus-expiry.png | L3 | 同 B7 |
| E14 | 全量清空「部分失败」分支驱动 | mockWxMethod removeStorage（函数形式）+ showModal 确认；9 个变体（v1~L） | **不可驱动**：automator 中 removeStorage 函数形式 mock 与 showModal mock 互斥（removeStorage 在场 → showModal 调用失效，弹窗不出现）；单 mock 各自有效已分别验证；挂起真实弹窗卡死 IDE modal 队列（`cli auto` 重连解锁）；native.confirmModal 对 wx.showModal 不生效。全清成功分支已 2 次运行态复现（clearDone 文案）；**部分失败分支归单测覆盖**（clear-results.test.js CR-009A 两用例：failures 精确点名/重试幂等） | e14-run.log、e14-clear-partial-failure 尝试截图、e14-clear-retry-success.png、e14-tap-danger-no-mock.png、tests/clear-results.test.js:113/135 | NOT-RUN（UI 运行态）/ 归单测 | 解除条件：IDE/automator 修复 mock 互斥或提供弹窗点击通道 |
| F15 | 五模块首页+设置中心视觉抽查 | 截图对照原型结构（原型锚点 pg-todo/pg-kit/pg-ledger:693、MODULE_ENTRIES 现序） | 五模块序 expiry→ledger→todo→weight→kit 与原型一致；各首页结构/文案方向一致 | f15-*.png 8 张、smoke 系列 | PASS | 375×812 L3 |
| F16 | 遗留数据处置 | E14 驱动中全量清空真实发生 → 经各模块真实 UI 入口重灌等效数据 | ledger 38.50 餐饮 11-14、weight 67.5(11-14)/69(11-12)/67(11-14)+身高 170kg、expiry 纯牛奶 2026-11-10/12 月——全部经真实入口（fab/quick-primary/记一笔/设置页），无脚本直改存储（唯一例外：prefs 影子键为构造「部分失败」前提用 setStorageSync 造过夹具，已随 final-clear 清掉） | restore-run.log、e14-db-snapshot-before-clear.json（清空前快照） | 已处置 | 差异：id/createdAt 变化；weightSettings.onboarded=false（原 true，引导卡会显示） |
| F17 | .drawer-title 36rpx vs design-tokens §5.5 | wxss:108（36rpx=18px 无衬线 700）vs tokens:764（衬线 20px/700/--text）vs 原型:222（衬线 21px）+ 目视 | 偏差属实：字体族无衬线（≠衬线）、字号 18px（≠20px）；权重/颜色符合 | f15-overview-drawer-open.png、overview/index.wxss:108、design-tokens.md:764、prototype:222 | **偏差→需修或 UX 有据豁免**（T-005 观察项裁定交主理人） | D-179① 先例仅适用工具名，不覆盖面板头 |

## 改动覆盖

| 改动/行为 | 对应TC/方法 | 当前结果 | 缺口 |
|---|---|---|---|
| 底栏 ov-tabbar（AS-1 方案A） | A1 automator XPath 真点 | PASS | — |
| F-02-AC-25 提示条 | A4-2 双路径运行态 | 连续录入路径 FAIL（BUG-QA2-1） | 修复后回归 |
| F-03-AC-03 编辑回详情 | A3 两轮运行态 | PASS | — |
| D-201 统计边界 | B5 三情形运行态 | PASS | — |
| F-07-AC-10/14 会话态失效 | C8/C9 运行态 | 栈外 DRAFTS 残留（BUG-QA2-2） | 修复后回归 |
| weight stats MA7 呈现 | D11 需求/原型/生产三方对照+运行态 | 缺口成立（BUG-QA2-4） | WF3 裁定修复 |
| 全量清空部分失败 UI | E14 模拟驱动 | NOT-RUN（mock 互斥阻塞） | 归单测 CR-009A；UI 渲染待环境解除后补 |

## 缺陷台账

| BUG-ID | 现象/复现 | 归属 | 严重度 | 证据 | 状态 |
|---|---|---|---|---|---|
| BUG-QA2-1 | 连续录入模式（默认开）下新增保存→点「完成」回首页→若新物品不匹配当前筛选，首页不给「刚保存未显示」提示条。根因：pages/add/index.js onSave 成功分支中连续录入分支（`if (!editing && d.continuousMode !== false) … return;`）在 `notifyHomeSaved(item.id)` 之前 return，savedItemId 永不设置（savedItemId 全仓唯一赋值点 add.js:97） | 源码（expiry home/add） | P2 | a4-run.log（a4f 轮 savedNotice=false）+ a4g 非连续路径对照 PASS（a4-saved-note-noncontinuous.png） | 待修（交主理人） |
| BUG-QA2-2 | 清空待办成功后，栈外残留的未保存草稿不失效：add 页有草稿→返回列表→经列表设置入口清空待办（add 不在栈内）→新进新增页显示「继续上一笔草稿」+旧标题。违反 F-07-AC-10「草稿全清、新增空表」。根因：pages/todo/add.js:50 模块级 DRAFTS 仅由栈内 add 实例的 invalidateSessionState 清除（settings/index.js:557-578 只遍历 getCurrentPages()） | 源码（todo/settings 挂接点契约） | P2 | c9-run.log（c9b 轮 hasDraft=true, title=QA清空测试草稿）+ c9-add-after-clear.png | 待修（交主理人） |
| BUG-QA2-4 | 体重趋势主图缺 MA7 虚线与图例：F-04 现行版:37「虚线=MA7（不足2条不画）」；原型 index.html:12382 图例「最近7次参考均值」（ma-key 2px dashed）+ chartSVG:12410-12414 `stroke-dasharray="4 3"` 参考线；生产 pages/weight/stats.js drawChart:327-387 仅画网格/实线/数据点，无 MA7 线、无图例。MA7 数字卡口径正确（ma7Title/ma7Hint） | 源码 vs 需求/原型（视觉缺口） | P2（信息在数字卡未丢，图表层缺失） | d11-weight-stats-canvas-no-ma7.png + 三方代码定位 | WF3 裁定 |
| （观察项 OBS-1） | 保质期首页空态文案与中央悬浮 fab 初始视口重叠（smoke-01/08），滚动后露出（smoke-09）且存在等价路径（fab=添加、分类chip=清筛选） | 视觉/可用性 | P3 观察 | smoke-01/08/09 对比 | 记录，交主理人酌情 |
| （观察项 OBS-2） | 物品详情环心同时显示「177 天」大数字与「177 天」小字，信息重复 | 视觉 | P3 观察 | smoke-10 | 记录 |

## 当前结论

- 计数：PASS 12（A1、A2、A3、A4-1、A4-2非连续、A4-3位置、B5、B6、B7-console、C8、C9栈内、F15）+ FAIL 2（A4-2连续=BUG-QA2-1、C9栈外=BUG-QA2-2）+ NOT-RUN 1（E14 UI 运行态，归单测 CR-009A）+ L3 3（B7/C10/E13 视口 375×812）+ 判定 2（D11 缺口成立、F17 偏差需裁定）+ 观察 2（OBS-1/2）。D12=需求侧裁定项。
- 本批必需验证是否满足：补验清单 17 项中 14 项有运行态结论；3 项视口 L3（环境限制，CLI 无机型切换）；E14 部分失败 UI 态归单测。核心闭环（expiry 编辑/筛选/底栏、ledger 统计边界、todo 重新开始/清空、weight 视觉、视觉抽查）全部实跑。
- 待复核旧证据：无（本批全部新跑）。
- 下一步：BUG-QA2-1/2/4 交主理人转开发修复（fix 后按影响面回归）；F17/D12 交需求侧/UX 裁定；375×812 视口需人工在 IDE GUI 切机型后补拍（L3 解除条件）。

## 供下游引用的原始证据定位

- run-id：qa-batch2 / 执行人：测得全 / 时间：2026-11-15 00:10~01:10（+08:00）
- 源码基线：git `4f3c565`（工作区干净）；实际运行构建：模拟器编译版本同基线
- 预期来源：任务书 A1~F17 + F-04/F-05/F-07 现行版 AC + design-tokens §5.5 + prototype/index.html 对应视图
- 原始证据完整性：qa-batch2/ 全部 log/png/json（脚本本体在 /var/folders/.../T/ 临时目录，关键脚本形态已内联记录于各 run.log 头部注释）
- 真实交互时点：底栏/列表/chip/按钮均为 element.tap 真点；确认框（删除/清空/重新开始）为 mockWxMethod showModal 驱动（原生弹窗自动化通道在本环境不可靠，已如实标注）；日期 picker 字段为 setData 驱动（原生控件不可注入）
- 冻结边界：本批操作后模拟器停于 pages/overview/index，未 quit；数据终态=重灌等效基线（差异见 F16）

## 切片交接

- 模拟器保留：pages/overview/index，端口 9420 自动化会话最后由 `cli auto` 重建（2026-11-15 ~01:05），未 quit
- 数据：items 1（纯牛奶）/ weights 3 / ledger 1（38.50 餐饮）/ 身高 170kg / 待办空 / prefs 已清（清空后 prefs 未再生成）
- 挂起弹窗：无（final2 clearDone=OK 收尾，modal 队列干净）
- 下一动作：BUG-QA2-1/2/4 修复后回归（回归路径已在本批记录，可复跑 a4f/a4g、c9、d11 方法）
