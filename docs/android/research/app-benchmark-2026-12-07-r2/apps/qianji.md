# 钱迹记账：第二轮功能与小组件调研

采集快照版本：4.5.6；本轮研究日期：2026-12-07。安装包版本来自静态清单，不声明为商店最新版本。

## 一、一页结论

本次会话可以看图，已目视复查抽样页面，范围见对应 UI 报告；其余结论按 L3／L4 标注。功能项代表有证据的入口或能力声明，不能据静态截图推导完成时长或完整操作步数。

- 记账共用表单骨架：支出、收入、转账共享面板；分类和快捷项替换。CC 可缩短现有本地表单的高频字段路径，新增转账须另定数据模型。
- 查询明细与汇总同屏：筛选结果先呈笔数与收支，再列明细。CC 已有查询聚合，应优先检查结果卡与数据中心的相同条件是否使用同一口径。
- 卡片就地显隐菜单：首页预算、近期统计卡可各自打开菜单；减少到设置寻找开关的成本。CC 今天页是否允许隐藏模块需要单独决定。
- 分类占比与趋势下钻：月年统计、图形切换、分类报表在一条浏览路径上。CC 已有分类和趋势数据，可研究筛选联动，不能重做既有统计。
- 小组件配置与预览同屏：不透明度、圆角、显示结余、三种颜色与重置保存同屏；可借鉴可见反馈，但任意配色应受对比度约束。

## 二、功能与设置清单

原快照和本轮真机补查分开列出。每个可见按钮仅证明入口存在；未重新保存业务数据。设置滚动区未被截图覆盖的部分不声称完整。

| 模块／页面 | 功能 | 用户几步完成 | 关键限制 | 证据 | 上一轮覆盖 | 借鉴度 |
| --- | --- | --- | --- | --- | --- | --- |
| qj-22-panel | 支出模式 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-22-panel](../evidence/digests/qj-22-panel.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-22-panel | 收入模式 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-22-panel](../evidence/digests/qj-22-panel.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-22-panel | 转账模式 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-22-panel](../evidence/digests/qj-22-panel.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-22-panel | 分类管理 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-22-panel](../evidence/digests/qj-22-panel.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-22-panel | 备注 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-22-panel](../evidence/digests/qj-22-panel.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-22-panel | 金额 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-22-panel](../evidence/digests/qj-22-panel.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-22-panel | 账户 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-22-panel](../evidence/digests/qj-22-panel.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-22-panel | 账本 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-22-panel](../evidence/digests/qj-22-panel.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-22-panel | 记账时间 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-22-panel](../evidence/digests/qj-22-panel.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-22-panel | 报销 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-22-panel](../evidence/digests/qj-22-panel.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-22-panel | 图片 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-22-panel](../evidence/digests/qj-22-panel.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-22-panel | 保存 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-22-panel](../evidence/digests/qj-22-panel.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-22-panel | 再记 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-22-panel](../evidence/digests/qj-22-panel.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-22-panel | 加法 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-22-panel](../evidence/digests/qj-22-panel.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-22-panel | 减法 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-22-panel](../evidence/digests/qj-22-panel.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-02-home | 月支出 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-02-home](../evidence/digests/qj-02-home.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-02-home | 月收入与结余 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-02-home](../evidence/digests/qj-02-home.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-02-home | 首页预算卡 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-02-home](../evidence/digests/qj-02-home.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-02-home | 最近七日支出 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-02-home](../evidence/digests/qj-02-home.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-02-home | 按日账单 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-02-home](../evidence/digests/qj-02-home.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-03-calendar | 月历切换 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-03-calendar](../evidence/digests/qj-03-calendar.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-03-calendar | 收支口径切换 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-03-calendar](../evidence/digests/qj-03-calendar.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-03-calendar | 本月信用卡事项 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-03-calendar](../evidence/digests/qj-03-calendar.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-04-report | 月报与年报 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-04-report](../evidence/digests/qj-04-report.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-04-report | 统计筛选 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-04-report](../evidence/digests/qj-04-report.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-04-report | 每日统计 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-04-report](../evidence/digests/qj-04-report.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-04-report | 图形切换 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-04-report](../evidence/digests/qj-04-report.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-04-report | 分类报表 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-04-report](../evidence/digests/qj-04-report.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-05-assets | 净资产 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-05-assets](../evidence/digests/qj-05-assets.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-05-assets | 资产分类 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-05-assets](../evidence/digests/qj-05-assets.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-05-assets | 资产隐藏与排序提示 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-05-assets](../evidence/digests/qj-05-assets.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-07-ledger | 新建账本 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-07-ledger](../evidence/digests/qj-07-ledger.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-07-ledger | 拖拽账本排序 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-07-ledger](../evidence/digests/qj-07-ledger.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-08-budget | 总预算 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-08-budget](../evidence/digests/qj-08-budget.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-08-budget | 分类预算 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-08-budget](../evidence/digests/qj-08-budget.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-09-reimburse | 报销升级说明 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-09-reimburse](../evidence/digests/qj-09-reimburse.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-10-search | 分类备注标签金额搜索 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-10-search](../evidence/digests/qj-10-search.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-10-search | 日期与账本筛选 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-10-search](../evidence/digests/qj-10-search.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-10-search | 搜索汇总 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-10-search](../evidence/digests/qj-10-search.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-10-search | 时间排序 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-10-search](../evidence/digests/qj-10-search.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-11-installment | 分期管理 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-11-installment](../evidence/digests/qj-11-installment.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-11-installment | 周期记账 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-11-installment](../evidence/digests/qj-11-installment.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-11-installment | 分期限制说明 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-11-installment](../evidence/digests/qj-11-installment.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-12-savings | 存钱计划入口 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-12-savings](../evidence/digests/qj-12-savings.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-14-settings | 主题 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-14-settings](../evidence/digests/qj-14-settings.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-14-settings | 桌面小部件 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-14-settings](../evidence/digests/qj-14-settings.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-14-settings | 自动记账 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-14-settings](../evidence/digests/qj-14-settings.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-14-settings | 资产管理 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-14-settings](../evidence/digests/qj-14-settings.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-14-settings | 多币种 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-14-settings](../evidence/digests/qj-14-settings.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-14-settings | 默认货币 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-14-settings](../evidence/digests/qj-14-settings.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-14-settings | 货币符号 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-14-settings](../evidence/digests/qj-14-settings.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-14-settings | 记账键盘 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-14-settings](../evidence/digests/qj-14-settings.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-14-settings | 账单显示效果 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-14-settings](../evidence/digests/qj-14-settings.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-14-settings | 标签开关 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-14-settings](../evidence/digests/qj-14-settings.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-14-settings | 标签管理 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-14-settings](../evidence/digests/qj-14-settings.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-15-theme | 跟随系统夜间 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-15-theme](../evidence/digests/qj-15-theme.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-15-theme | 主题选择 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-15-theme](../evidence/digests/qj-15-theme.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-16-widget | 不透明度 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-16-widget](../evidence/digests/qj-16-widget.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-16-widget | 圆角 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-16-widget](../evidence/digests/qj-16-widget.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-16-widget | 显示结余 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-16-widget](../evidence/digests/qj-16-widget.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-16-widget | 背景颜色 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-16-widget](../evidence/digests/qj-16-widget.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-16-widget | 文字颜色 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-16-widget](../evidence/digests/qj-16-widget.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-16-widget | 副文字颜色 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-16-widget](../evidence/digests/qj-16-widget.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-16-widget | 重置 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-16-widget](../evidence/digests/qj-16-widget.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-16-widget | 保存配置 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-16-widget](../evidence/digests/qj-16-widget.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-17-auto | 无障碍记账状态 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-17-auto](../evidence/digests/qj-17-auto.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-17-auto | 截图记账状态 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-17-auto](../evidence/digests/qj-17-auto.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-17-auto | 账单图片 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-17-auto](../evidence/digests/qj-17-auto.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-17-auto | 自动提取备注 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-17-auto](../evidence/digests/qj-17-auto.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-17-auto | 重复账单检测 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-17-auto](../evidence/digests/qj-17-auto.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-17-auto | 日志信息 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-17-auto](../evidence/digests/qj-17-auto.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-17-auto | 问题反馈 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-17-auto](../evidence/digests/qj-17-auto.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-21-settings-bottom | 首页预算模块 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-21-settings-bottom](../evidence/digests/qj-21-settings-bottom.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-21-settings-bottom | 首页本周汇总 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-21-settings-bottom](../evidence/digests/qj-21-settings-bottom.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-21-settings-bottom | 展开二级分类 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-21-settings-bottom](../evidence/digests/qj-21-settings-bottom.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-21-settings-bottom | 账单资产名称 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-21-settings-bottom](../evidence/digests/qj-21-settings-bottom.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-21-settings-bottom | 分类环比 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-21-settings-bottom](../evidence/digests/qj-21-settings-bottom.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-21-settings-bottom | 金额颜色 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-21-settings-bottom](../evidence/digests/qj-21-settings-bottom.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-21-settings-bottom | 使用指南 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-21-settings-bottom](../evidence/digests/qj-21-settings-bottom.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-21-settings-bottom | 隐私政策 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-21-settings-bottom](../evidence/digests/qj-21-settings-bottom.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-21-settings-bottom | 版本信息 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-21-settings-bottom](../evidence/digests/qj-21-settings-bottom.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-21-settings-bottom | 备案信息 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-21-settings-bottom](../evidence/digests/qj-21-settings-bottom.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-21-settings-bottom | 公众号 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-21-settings-bottom](../evidence/digests/qj-21-settings-bottom.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-21-settings-bottom | 小红书 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-21-settings-bottom](../evidence/digests/qj-21-settings-bottom.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |
| qj-21-settings-bottom | 好评入口 | 完整链路步数未核实 | 当前页可见；保存、撤销、付费及后续状态未实走 | L3 [qj-21-settings-bottom](../evidence/digests/qj-21-settings-bottom.txt) | 已有快照，新增逐项复核 | 按候选清单判断 |

### 本轮真机补查

下表为用户授权后实际导航到达的页面。步数从指定起点计，只计点击和滚动，不包括冷启动或业务保存；截图亲自目视，结构独立保存。设备、版本、操作边界详见 [补查记录](../evidence/device-20261207/README.md)。

| 起点与操作步数 | 到达页／功能 | 新观察与限制 | 证据 |
| --- | --- | --- | --- |
| 首页 → 菜单 → 设置·关于，2点击＋1次上滑 | 设置中段 | 看见账单导入／导出／清除、实验室、卡片备份、密码保护、语言；秒开模式说明启动直接进入记账。没有执行写操作。 | L1/L3 [真机 qianji-settings-middle](../evidence/device-20261207/qianji-settings-middle.png)／[结构](../evidence/device-20261207/qianji-settings-middle.json) |
| 设置中段再上滑1次 | 设置下段 | 金额千分位、按键震动、首页预算／本周汇总、展开二级分类、资产名称、分类环比、金额颜色，保持原值。 | L1/L3 [真机 qianji-settings-lower](../evidence/device-20261207/qianji-settings-lower.png)／[结构](../evidence/device-20261207/qianji-settings-lower.json) |

## 三、桌面小组件全表

静态共 16 个 provider，逐个列出，不以名字后缀猜目标格数。配置活动仅证明声明；会员限制、真实配置项和添加成功率均未实测。

| 名称 | 显示内容证据 | 声明配置活动 | 最小尺寸与目标格数 | 刷新 | 会员边界 | 证据 |
| --- | --- | --- | --- | --- | --- | --- |
| 每日柱状图 · AppWidgetMonthBar4x2Honor | @string/app_widget_desc_monthbar 「每日柱状图」 | com.mutangtech.qianji.appwidget.monthbar.AppWidgetMonthBar4x2ConfigureActivity | 320×152 dp；目标 未声明 | 120 分钟（声明） | 未核实 | L4 providers.txt 第1项，xml/app_widget_month_bar4x2_info_honor |
| 每日柱状图 · AppWidgetMonthBar4x2MIUI | @string/app_widget_desc_monthbar 「每日柱状图」 | com.mutangtech.qianji.appwidget.monthbar.AppWidgetMonthBar4x2ConfigureActivity | 250×110 dp；目标 未声明 | 120 分钟（声明） | 未核实 | L4 providers.txt 第2项，xml/app_widget_month_bar4x2_info |
| 预算信息 · AppWidgetBudget2x2Honor | @string/app_widget_desc_widget2x2 「预算信息」 | com.mutangtech.qianji.appwidget.budget2x2.AppWidgetBudget2x2ConfigureActivity | 152×132 dp；目标 未声明 | 120 分钟（声明） | 未核实 | L4 providers.txt 第3项，xml/app_widget_budget2x2_info_honor |
| 预算信息 · AppWidgetBudget2x2MIUI | @string/app_widget_desc_widget2x2 「预算信息」 | com.mutangtech.qianji.appwidget.budget2x2.AppWidgetBudget2x2ConfigureActivity | 110×110 dp；目标 未声明 | 120 分钟（声明） | 未核实 | L4 providers.txt 第4项，xml/app_widget_budget2x2_info |
| 当月汇总 · AppWidgetFull2x1Honor | @string/app_widget_desc_full2x2 「当月汇总」 | com.mutangtech.qianji.appwidget.full2x2.AppWidgetFull2x2ConfigureActivity | 152×132 dp；目标 未声明 | 120 分钟（声明） | 未核实 | L4 providers.txt 第5项，xml/app_widget_full2x2_info_honor |
| 当月汇总 · AppWidgetFull2x1MIUI | @string/app_widget_desc_full2x2 「当月汇总」 | com.mutangtech.qianji.appwidget.full2x2.AppWidgetFull2x2ConfigureActivity | 110×110 dp；目标 未声明 | 120 分钟（声明） | 未核实 | L4 providers.txt 第6项，xml/app_widget_full2x2_info |
| 当天和当月数据 · AppWidgetDailyInfo2x2Honor | @string/app_widget_desc_daily_info2x2 「当天和当月数据」 | com.mutangtech.qianji.appwidget.dailyinfo2x2.AppWidgetDailyInfo2x2ConfigureActivity | 152×132 dp；目标 2×2 | 120 分钟（声明） | 未核实 | L4 providers.txt 第7项，xml/app_widget_daily_info2x2_info_honor |
| 当天和当月数据 · AppWidgetDailyInfo2x2MIUI | @string/app_widget_desc_daily_info2x2 「当天和当月数据」 | com.mutangtech.qianji.appwidget.dailyinfo2x2.AppWidgetDailyInfo2x2ConfigureActivity | 110×110 dp；目标 2×2 | 120 分钟（声明） | 未核实 | L4 providers.txt 第8项，xml/app_widget_daily_info2x2_info |
| 热力图 · AppWidgetHeatmap2x2Honor | @string/app_widget_desc_hotmap2x2 「热力图」 | com.mutangtech.qianji.appwidget.heatmap2x2.AppWidgetHeatmap2x2ConfigureActivity | 152×132 dp；目标 未声明 | 120 分钟（声明） | 未核实 | L4 providers.txt 第9项，xml/app_widget_hotmap2x2_info_honor |
| 热力图 · AppWidgetHeatmap2x2MIUI | @string/app_widget_desc_hotmap2x2 「热力图」 | com.mutangtech.qianji.appwidget.heatmap2x2.AppWidgetHeatmap2x2ConfigureActivity | 110×110 dp；目标 未声明 | 120 分钟（声明） | 未核实 | L4 providers.txt 第10项，xml/app_widget_hotmap2x2_info |
| 最近七日汇总 · AppWidgetLatestXDays4x2Honor | @string/app_widget_desc_latestxdays4x2 「最近七日汇总」 | com.mutangtech.qianji.appwidget.latestxdays4x2.AppWidgetLatestXDaysConfigureActivity | 320×152 dp；目标 未声明 | 120 分钟（声明） | 未核实 | L4 providers.txt 第11项，xml/app_widget_latestxdays4x2_info_honor |
| 最近七日汇总 · AppWidgetLatestXDays4x2MIUI | @string/app_widget_desc_latestxdays4x2 「最近七日汇总」 | com.mutangtech.qianji.appwidget.latestxdays4x2.AppWidgetLatestXDaysConfigureActivity | 250×110 dp；目标 未声明 | 120 分钟（声明） | 未核实 | L4 providers.txt 第12项，xml/app_widget_latestxdays4x2_info |
| 钱迹记账 · LauncherWidgetPro4x1 | 用途仅由名称推断，未验证运行 | 未声明 | 250×40 dp；目标 未声明 | 120 分钟（声明） | 未核实 | L4 providers.txt 第13项，xml/app_widget_mini_4x1_info |
| 钱迹记账 · AppWidgetFull3x1 | 用途仅由名称推断，未验证运行 | 未声明 | 180×40 dp；目标 未声明 | 120 分钟（声明） | 未核实 | L4 providers.txt 第14项，xml/app_widget_mini_3x1_info |
| 免息期-小 · GracePeriodSmallProvider | 用途仅由名称推断，未验证运行 | 未声明 | 110×110 dp；目标 未声明 | 30 分钟（声明） | 未核实 | L4 providers.txt 第15项，xml/app_widget_grace_period_small_info |
| 免息期-中 · GracePeriodMediumProvider | 用途仅由名称推断，未验证运行 | 未声明 | 250×110 dp；目标 未声明 | 30 分钟（声明） | 未核实 | L4 providers.txt 第16项，xml/app_widget_grace_period_medium_info |

## 四、用户声音

公开官网资料支持低干扰、基础记账和跨端等定位，但官方卖点不能代表用户赞扬频率；本轮没有取得带时间且可复核的评论样本，优缺点热度不作排名。

没有获得可复核的代表性评论样本，不能写“称赞最多／抱怨最多”。下列取舍优先使用设备快照与 CC 的产品边界；公开页面摘录口径见 [来源说明](../evidence/continuation/public-sources.md)。

## 五、借鉴点深化

### 1. 记账共用表单骨架

支出、收入、转账共享面板；分类和快捷项替换。CC 可缩短现有本地表单的高频字段路径，新增转账须另定数据模型。 证据：L3 [qj-22-panel](../evidence/digests/qj-22-panel.txt)。

### 2. 查询明细与汇总同屏

筛选结果先呈笔数与收支，再列明细。CC 已有查询聚合，应优先检查结果卡与数据中心的相同条件是否使用同一口径。 证据：L3 [qj-10-search](../evidence/digests/qj-10-search.txt)。

### 3. 卡片就地显隐菜单

首页预算、近期统计卡可各自打开菜单；减少到设置寻找开关的成本。CC 今天页是否允许隐藏模块需要单独决定。 证据：L3 [qj-02-home](../evidence/digests/qj-02-home.txt)。

### 4. 分类占比与趋势下钻

月年统计、图形切换、分类报表在一条浏览路径上。CC 已有分类和趋势数据，可研究筛选联动，不能重做既有统计。 证据：L3 [qj-04-report](../evidence/digests/qj-04-report.txt)。

### 5. 小组件配置与预览同屏

不透明度、圆角、显示结余、三种颜色与重置保存同屏；可借鉴可见反馈，但任意配色应受对比度约束。 证据：L3 [qj-16-widget](../evidence/digests/qj-16-widget.txt)。

### 6. 能力状态与下一步

方式列表同时写机制和未授权、未开启状态。CC AI 服务已经区分配置和检查，应复用真实状态而非另造在线承诺。 证据：L3 [qj-17-auto](../evidence/digests/qj-17-auto.txt)。

### 7. 未来事项按日期浏览

月历旁列期限事项，形成日期到记录的入口。CC 可基于现有待办和物品事实形成未来范围预览，不复制数据。 证据：L3 [qj-03-calendar](../evidence/digests/qj-03-calendar.txt)。

### 8. 重复录入的显式处置

重复账单检测显示弹窗确认策略；用于提示潜在重复，不能将相同金额或名称直接判成重复并丢弃。 证据：L3 [qj-17-auto](../evidence/digests/qj-17-auto.txt)。

### 9. 多币种与显示币种

多币种开关和默认货币是独立选项。引入汇率、账户余额会增加 CC 金额口径复杂度，先保留范围外候选。 证据：L3 [qj-14-settings](../evidence/digests/qj-14-settings.txt)。

### 10. 多账本分隔与排序

账本列表提供新建和拖拽排序。CC 当前单本地账务模型不应仅因竞品存在就复制账本系统。 证据：L3 [qj-07-ledger](../evidence/digests/qj-07-ledger.txt)。

### 11. 预算与消费评价

预算设定与分类预算入口清晰，但 CC 明确不做消费预算或评价，本候选只记录冲突。 证据：L3 [qj-08-budget](../evidence/digests/qj-08-budget.txt)。

### 12. 周期记账与分期

分期说明明确自动入账、记录可修改、分期任务不可修改。自动财务写入需要独立确认机制，不能作为普通 UI 优化。 证据：L3 [qj-11-installment](../evidence/digests/qj-11-installment.txt)。

## 六、相对上一轮的更正

`qj-07/10/11/12/13/14` 的失败版本确为预算弹层，但去掉 `-FAIL` 的成功重拍存在，不能全判无证据。`qj-18-multicurrency` 只到设置页，不能算币种选择弹层完整走查。小于2%的文字未明确隐藏的是扇区还是标签，不能建议在 CC 统计中丢弃小额分类。

完整逐条对账见 [更正表](../corrections.md)；对 CC 的缺口判断以十份现状底稿为依据。

## 七、未覆盖与证据边界

已补设置中段和下段，确认导入、导出、清除账单、实验室、卡片备份、密码保护、语言、秒开模式、金额千分位和震动入口。未打开其全部子菜单；没有实际保存、报销升级、多币种换算、分期入账、同步或自动记账。

本轮已在用户手机导航补查并截图。没有购买会员、联网同步、执行自动记账、触发系统通知或测量后台刷新；没有点击业务保存或改变设置。APK 字符串只证明文本存在；配置声明不证明活动可达；截图不能证明渲染实现或共享组件。

## 八、候选清单

| 来源编号 | 候选 | 证据 | 主责区域 | 承接 | 借鉴度 |
| --- | --- | --- | --- | --- | --- |
| qianji#0 | 记账共用表单骨架 | L3 [qj-22-panel](../evidence/digests/qj-22-panel.txt) | a2-ledger | BJ-01 | 按现状复核；冲突项不自动实施 |
| qianji#1 | 查询明细与汇总同屏 | L3 [qj-10-search](../evidence/digests/qj-10-search.txt) | a2-ledger | BJ-02 | 按现状复核；冲突项不自动实施 |
| qianji#2 | 卡片就地显隐菜单 | L3 [qj-02-home](../evidence/digests/qj-02-home.txt) | a5-today-hub | BJ-03 | 按现状复核；冲突项不自动实施 |
| qianji#3 | 分类占比与趋势下钻 | L3 [qj-04-report](../evidence/digests/qj-04-report.txt) | a2-ledger | BJ-04 | 按现状复核；冲突项不自动实施 |
| qianji#4 | 小组件配置与预览同屏 | L3 [qj-16-widget](../evidence/digests/qj-16-widget.txt) | a8-widgets | BJ-05 | 按现状复核；冲突项不自动实施 |
| qianji#5 | 能力状态与下一步 | L3 [qj-17-auto](../evidence/digests/qj-17-auto.txt) | a7-settings | BJ-06 | 按现状复核；冲突项不自动实施 |
| qianji#6 | 未来事项按日期浏览 | L3 [qj-03-calendar](../evidence/digests/qj-03-calendar.txt) | a5-today-hub | BJ-07 | 按现状复核；冲突项不自动实施 |
| qianji#7 | 重复录入的显式处置 | L3 [qj-17-auto](../evidence/digests/qj-17-auto.txt) | a2-ledger | 新增 | 按现状复核；冲突项不自动实施 |
| qianji#8 | 多币种与显示币种 | L3 [qj-14-settings](../evidence/digests/qj-14-settings.txt) | a2-ledger | 新增 | 按现状复核；冲突项不自动实施 |
| qianji#9 | 多账本分隔与排序 | L3 [qj-07-ledger](../evidence/digests/qj-07-ledger.txt) | a2-ledger | 新增 | 按现状复核；冲突项不自动实施 |
| qianji#10 | 预算与消费评价 | L3 [qj-08-budget](../evidence/digests/qj-08-budget.txt) | a2-ledger | 新增 | 按现状复核；冲突项不自动实施 |
| qianji#11 | 周期记账与分期 | L3 [qj-11-installment](../evidence/digests/qj-11-installment.txt) | a2-ledger | 新增 | 按现状复核；冲突项不自动实施 |
