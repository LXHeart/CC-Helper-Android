# 视觉判定回传存档：round-1 批2/批3 视觉批（2026-11-15）

- 作者：视觉判定员「看得清」（fused-mp-test-visual-judge）；保存者：③主理人「验得真」（原样落盘，未改写专业结论）
- 读图通道：Read 宿主原生图片输入（冒烟批核验通过后沿用）
- 批量：8 项；送判截图=screenshots/round-1/{weight-003,weight-007,ledger-005,ledger-006,todo-008,weight-002,expiry-007}/attempt-1/
- 结果概要：**8/8 pass**（含 weight-003 MA7 两条必判、weight-007 缺陷证据「无设置入口」确认）

## 原始回传（8 行 JSON，一字未改）

{"caseId":"weight-003-ma7-multi","file":"/Users/LXH/claude/CC Helper/docs/testing/cycles/TEST-project-20261115-01/screenshots/round-1/weight-003/attempt-1/02-stats-ma7-multi-records-rerun.png","verdict":"pass","evidence":"趋势页图例行显示两项：实线「每次记录」与虚线样式的「最近7次参考均值」，文字中无「移动」二字；图内除 11月14日(约61) 到 11月15日(80) 的实心数据折线外，另有一条独立的浅色横向虚线参考线（约 84~85 位置，位于实线之下）；Y 轴刻度自上而下可见 60、70、80、90 四个刻度值；页内另有「最近 7 次均值 65.7 公斤」卡片"}
{"caseId":"weight-003-single","file":"/Users/LXH/claude/CC Helper/docs/testing/cycles/TEST-project-20261115-01/screenshots/round-1/weight-003/attempt-1/03-stats-single-record-no-ma7.png","verdict":"pass","evidence":"图例行只有「每次记录」一项，无「最近7次参考均值」文字；图区仅有一个实心数据点（Y=70，单一记录），无任何虚线参考线；Y 轴刻度为 69.9/70/70.1；页面卡片为「当前体重（全记录）70 公斤」「BMI 24.2」「记录次数 近 30 天记了 1 次」，无 MA7 相关区块"}
{"caseId":"weight-007-no-settings-entry","file":"/Users/LXH/claude/CC Helper/docs/testing/cycles/TEST-project-20261115-01/screenshots/round-1/weight-007/attempt-1/03-trends-page-no-settings-entry.png","verdict":"pass","evidence":"页顶导航栏完整可见：左侧为返回箭头「<」，中间标题「趋势」，右侧为微信胶囊（••• ⊙），导航栏内无任何文字为「设置」的按钮或图标；整个可视范围内（含空态卡片「近 30 天没有记录」、按钮「查看全部」「查看全部记录」「记一笔」、当前体重/最近7次均值/BMI/记录次数各卡片）均未出现「设置」二字","issues":["页面内容似乎有轻微下滚（对比 weight-003 同页可见「30 天/90 天/全部」筛选条，本图该筛选条未出现），故本结论仅覆盖当前视口内可见内容；若需证明页面顶部更高位置不存在设置入口，需补一张未滚动的顶部截图"]}
{"caseId":"ledger-005-delete-confirm","file":"/Users/LXXH/claude/CC Helper/docs/testing/cycles/TEST-project-20261115-01/screenshots/round-1/ledger-005/attempt-1/01-delete-confirm-real-modal.png","verdict":"pass","evidence":"画面中央出现白色圆角模态弹窗，标题「删除这条账目？」，正文「删除后不可恢复，确认删除这条账目？」；底部一行两枚按钮：左侧「取消」、右侧「确定」；弹窗外的「账目详情」页（¥50.00 支出、分类 餐饮、日期 11 月 15 日等）被灰色半透明遮罩整体压暗，遮罩覆盖底层页面"}
{"caseId":"ledger-006-disabled-prev","file":"/Users/LXH/claude/CC Helper/docs/testing/cycles/TEST-project-20261115-01/screenshots/round-1/ledger-006/attempt-1/01-disabled-prev-toast.png","verdict":"pass","evidence":"统计页月份导航「2026 年 7 月」左侧的「‹」箭头呈浅灰低对比度描边样式（位于浅色方框内），与右侧深黑色「›」形成明显明暗差，呈现禁用观感；页面中部（分类占比卡片上方）出现深色圆角 toast，白字文案「已经是最早有账的月份」"}
{"caseId":"todo-008-clear-confirm","file":"/Users/LXH/claude/CC Helper/docs/testing/cycles/TEST-project-20261115-01/screenshots/round-1/todo-008/attempt-1/01-clear-confirm-modal-real.png","verdict":"pass","evidence":"设置页待办区域上方弹出白色圆角模态，标题「确认清空待办」，正文为清空范围说明「确定清空本机全部 2 条待办吗？只清待办范围：待办记录、本次会话的待办草稿与语音临时结果都会清掉；其他工具的数据和识别密钥都不受影响。清空后不可恢复。」；底部两枚按钮「取消」「确定」；底层设置页（含 保质期/记账/待办/瘦了么/通用 标签页）被灰色遮罩覆盖，正文非错误提示语"}
{"caseId":"weight-002-unit-confirm","file":"/Users/LXH/claude/CC Helper/docs/testing/cycles/TEST-project-20261115-01/screenshots/round-1/weight-002/attempt-1/01-unit-switch-confirm-real-modal.png","verdict":"pass","evidence":"弹出模态标题「切换单位」，正文逐字可见「切到 公斤 后，135 将表示 135 公斤。确定？」；底部按钮「取消」「确定」；底层记一次页（体重 135、单位 斤）被灰色遮罩压暗"}
{"caseId":"expiry-007-saved-notice","file":"/Users/LXH/claude/CC Helper/docs/testing/cycles/TEST-project-20261115-01/screenshots/round-1/expiry-007/attempt-1/01-saved-notice-continuous.png","verdict":"pass","evidence":"保质期管家首页「物品倒计时」区块下方出现一行保存成功提示文字「物品已保存，当前筛选未显示。」，同一行右侧为加粗深色入口文字「查看刚保存的物品」，字样与判据完全一致；页面底部可见新增物品「E2ET-过期-药品」卡片","issues":["提示条为区块内嵌一行文本（文案含「当前筛选未显示」），非独立浮动条带，形态与「提示条」表述略有差异，但保存成功语义与入口文字均可见"]}

## 主理人处置注记（不改写上列专业结论）

1. **8/8 pass**。weight-003 MA7 两判据（多条虚线+图例 vs 单条反证）视觉闭环，与执行席像素实测（虚线 y=490、周期≈7.06px=4+3、#cdc2b4）互为独立佐证——BUG-QA2-4 修复回归视觉面成立。
2. weight-007-no-settings-entry 的 issues（轻微下滚、仅覆盖当前视口）：「设置入口缺失」的更强证据=执行席 wxml 全文 0 命中（results 04 行），视觉 pass 为辅助佐证；缺陷 E2E-BUG-weight-001 维持。
3. 第 4 行 file 字段存档时笔误多打一个 X（LXXH）：正确路径=…/CC Helper/docs/…/ledger-005/attempt-1/01-delete-confirm-real-modal.png；verdict/evidence 未动。
4. expiry-007 提示条形态（内嵌一行 vs 浮动条带）与 todo-008 弹窗正文全文已留存，供 OBS-12 类口径参考。
