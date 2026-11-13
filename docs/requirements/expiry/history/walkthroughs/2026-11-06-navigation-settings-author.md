# C-014 原型作者交付与缺证记录

- 周期：2026-11-06-navigation-settings-expiry；版本：2026-11-06-3；作者：原型师接续席。依据 D-205–D-211、C-014 与当前模块需求、设计席 2026-11-06-navigation-settings-design.md。
- 当前入口：`prototype/index.html`（同目录 core.js）；单文件离线包：`prototype/dist/保质期管家-原型.html`。仅通过 `node tools/export_prototype.js --no-render` 生成；本席未打开浏览器、未连接生产写接口。
- 源：15110 行（wc）/ 942933 字节 / SHA-256 `a0e91357c28b4c8f72d3874bba09ca4e7b5385bf808cc451b2d9f6064df0be22`。
- 离线：1015147 字节 / SHA-256 `12b118b8078baab4856a35e88f98e6501be9808a5722953ad06741602ce70ab9`。导出器 split 行计数含末尾空行，显示源15111/产物16258；数字登记采用 wc 口径。
- 当前稿：完成用户1–4明确反馈与D211有限连续流程。已有147项工作区改动保留。239项生产/core保护指纹无变化，core两端逐字节相同。机器明细见 `2026-11-06-navigation-settings-fingerprints.json`。

## 变更与 F / AC / view 映射

| 依据 | 当前实现与视图 | 作者检查 |
|---|---|---|
| ledger F-02-AC-21–24 / D205–206 | `mp-ledger-add`、`mp-ledger-note-dialog`、`mp-ledger-stats`：只保来源返回，删除Observer追加总览；备注弹窗独立临时值，0–50 Unicode字计数，取消/遮罩/Escape/返回不提交，确定只回填表单，焦点圈定并回入口 | 单返回、取消三分支、50字、焦点循环、无新增账目 |
| todo F-01/F-02主动作 / D207 | `.td-bottom`保左右16，子按钮margin0、width100%、border-box、min48；共享主按钮56未修改 | CSS契约隔离断言；实际居中未验证 |
| expiry F-05-AC-10–13；ledger F-06；todo F-07/F-08；weight F-05 / D210 | `mp-app-settings`按expiry/ledger/todo/weight分组，通用识别/数据/隐私一份；`mp-ledger-settings`、`mp-weight-settings`为业务子页；中心/子页无保质期底栏；来源保留月/类型/tab/window/scroll/draft | ledger统计与表单、todo未来tab、weight90天窗口往返；子页目标取消 |
| expiry F-01-AC-11–13 | `mp-expiry-home`/home：筛选摘要同时显示分类、状态与含已处理；入口前置列表标题旁；筛选空态保留；新增不匹配给查看刚保存物品 | 组合筛选新增/回详情后仍保原筛选；已处理入口位置为静态代码检查 |
| expiry F-02-AC-21–25 | `mp-expiry-add`/add：显式新建初始化；日历/分类/设置往返保同表单；取消清本次表单回来源；批量保存清三组日期，仅分类预填；完成回物品列表；初始中性帮助 | 新建取消后另入口再建、分类/日期/设置辅助往返、连续保存/完成 |
| expiry F-03-AC-03–06 | `mp-expiry-detail`/detail：编辑取消/保存回同id；详情返回列表或提醒来源；删除失败留详情、成功回来源重算；日期无效给修正说明；未新增详情恢复提醒 | 提醒→详情→编辑取消/保存→删除失败/成功连续序列 |
| expiry F-04-AC-03–05 | `mp-expiry-category`/categories：新建顶栏入口；创建/改名失败保弹层输入；Escape/遮罩取消不写；删除选中空分类清lastCategory并修正筛选 | 创建写失败输入保留，删除选中分类后经中心回列表 |
| expiry F-06-AC-05–07 | `mp-expiry-alerts`/alerts：详情返程滚动保留；队列空态中性；已停止提醒分区合法恢复保留，详情恢复仍v1.1（D173） | 提醒返程/空态；旧恢复行为保持 |
| expiry F-07-AC-12–14 | `mp-app-settings`导出/清空：既有ledgerEntries映射S.entries，加既有todo/weight字段；不增加ledger信封；全量清空先commit成功后失效四模块草稿/引用/回调/密钥；成功留中心 | JSON字段/原形核对；取消/存储失败数据不变；成功全清、旧ledger回调不复活、返回合法空态 |

## 作者证据与适用边界

- `2026-11-06-navigation-settings-check.js`：Node VM + jsdom，默认17项；无网络、无浏览器、无真实布局。运行命令 `TZ=Asia/Shanghai node docs/requirements/expiry/history/walkthroughs/2026-11-06-navigation-settings-check.js`。最终日志同名 `.log`：17通过/0失败、无收集到的初始化/DOM错误。独立场景之间重置，场景内不清状态；关键序列已连续执行。
- `2026-11-06-navigation-settings-negative.log`：仅三个临时副本负例，对应分类入口丢失、提醒空态误推全部有效、初始名称帮助丢失；3/3被新判据捕获，产品源未改变。不是全量mutation。
- `2026-11-06-navigation-settings-export.log`：纯导出成功，自包含构建与静态校验完成；并不证明画面或真实点击通过。
- 本轮中间态曾跑一次selfcheck，旧文案/帮助判据3组失败，另有在写PRD/交接数字相关失败。只维护 tools/selfcheck.js 的三组新授权语义，未删原禁用、关闭/静音分叉判据。最终全套selfcheck、数字登记、minicheck/DoD/变异预检由主理人集中执行，不沿用旧PASS。

## 守卫调整依据

1. D210统一中心中“分类管理”动作显示为“物品分类”+管理按钮，断言保留其可见入口与其他设置内容。
2. D211明确队列空不能推断全部有效：旧“所有物品都在保质期内，安心”改“当前没有待提醒物品”，额外拒绝旧推断；通知关闭/已停止提醒分叉检查保留。
3. D211初始缺项中性帮助：名称/分类仍对应nameErr/catErr、保存禁用规则保留；改断言新帮助文本，并拒绝“保存键禁用原因”内部文案。没有删除校验错误判据。

mutation-check.js未修改；主理人集中预检有失配时按具体锚定位。

## 设计反馈、缺证与下一步

- 已落设计席规则：居中纸白备注弹窗max360、左右至少16、padding16、textarea112；键盘弹窗时隐藏，关闭恢复；待办底栏16与子按钮约束；暖纸颜色及受管87/32与主按钮56保留；统一中心/子页单返回。
- 目标画布375×812、390×844，补验375×667小屏。当前没有同版截图，也没有设计师当前画面目视反馈；视觉 **NOT-VERIFIED**。没有真实浏览器点击、滚动位置/触控命中、键盘遮挡验证；行为 **NOT-VERIFIED**。隔离scroll数值和焦点断言不能替代实际画面。
- 历史file入口拒绝来源C-010:23。本席遵守不重试、不换协议/CDP/localhost绕过；本轮没有新的浏览器拒绝实测，不能说所有能力永久不可用。
- 模拟限制：ledger/todo/weight为内存数据，expiry沿既有H5本地存储；识别不联网/不录音；导出覆盖当前演示态，清空为原型模拟，不代表小程序生产储存与权限已验。无真实服务/真机验收。
- 本席源、离线、守卫和作者记录冻结；交主理人更新handoff/数字、安排当前版本独立评审。旧未答业务事项、D173 v1.1边界保持。

## Engineering-only anchor correction after freeze

- 主理人预检指出 M68/M69/M125 锚点因本轮范围变更失配；仅定点更新 `tools/mutation-check.js`，未改产品源或离线包。
- M68 `from/to` 同步全量清空 `DB.ledgerEntries / todo / weights / weightSettings / lastCategory / lastShelfByCat` 的当前实现，变异仍只验证默认分类被误删。
- M69 `from/to` 同步 F-05 导出四模块说明，变异仍只删除“暂不支持导回本应用”语义。
- M125 同步新来源标签与 25 调用标签；`to` 保持错误 26，专门验证数字漂移可捕获。
- 针对性记录：`2026-11-06-navigation-settings-anchor-check.log`，3/3 正常锚点通过、3/3 负例捕获、3/3 唯一锚点、产品源/离线 SHA 不变；未跑全量 mutation。
