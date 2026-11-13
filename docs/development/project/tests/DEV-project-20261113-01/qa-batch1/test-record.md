# DEV-project-20261113-01 QA批1 验证执行 qa-batch1

日期/执行人：2026-11-14 04:05~04:35 Asia/Shanghai　执行：QA（测得全）
阶段：T-003 遗留冒烟（模块增量收尾）+ 批0 遗留补验 + AC 回链
代码基线：`9b19494`（工作区=基线，干净）　需求版本：project prd 2026-11-06-3 / F-01 2026-11-06-3 / 原型 2026-11-06-4 修订1
环境：微信开发者工具（WeChatLib 3.18.0）+ wechatide CLI v0.3.11（clientName=ZCode，loginExpired:false，token 不需要）+ miniprogram-automator 0.13.0 connect（自动化端口 9420 由 l2 同款 `cli auto --auto-port` 对已开窗项目启用，未重复 launch）
Mock/模拟器/真机边界：全部为**模拟器真实页面操作**（iPhone 12/13 390×844）；无真机、无真实平台回调；表单填充沿用 l2 既有口径（setData 灌字段+真点保存）；toast/确认弹窗用 mockWxMethod 捕获（真实调用与 mock 分列）；B 项为 /tmp git archive 隔离副本 node 运行（wx 桩）。
选取范围及依据：主理人收尾记录 `t003/t003-chief-checks.md` 归 QA批1 全部未完成项 + T-project-003 完成标准 + project F-01 F9.1~F9.8 / A24~A33；用例 TC-project-201~210。

## AC/TC 回链总表

| AC-ID/P-ID | TC-ID | 要求的方法/环境 | 实际方法/环境 | 命令或步骤、预期/实际 | 证据路径 | 结果 | 限制/解除条件 |
|---|---|---|---|---|---|---|---|
| F9.1 冷启动落今日总览/无 tabBar 挂载 | TC-205 前置+主理人冒烟 | 模拟器冷启动 | automator connect 后冷启动落 `pages/overview/index`；app.json 无 tabBar（主理人已核）；本批两次 simulator_refresh 冷启动均落总览 | 预期落总览无报错/实际一致 | qa1-phase2-run.log、t003-chief-checks.md §三 | PASS | 真机冷启动未验（独立验收范围） |
| F9.1/保质期底栏「＋」 | TC-project-201 | 模拟器真实点击 | automator XPath 穿透 `ov-tabbar`（`//*[@class="fab"]`）真点 | 预期进 pages/add/index 带 `from=fab`、navigateTo 压栈、返回回首页/实际一致（aria-label=添加物品） | qa1-run.log、qa1-tc201-add-via-fab.png | PASS | — |
| F9.1/保质期底栏「设置」+列表状态保活 | TC-project-202 | 模拟器真实点击 | 先点 `.stat.expired` 设筛选（filterText=已过期）→ 穿透点设置槽位 | 预期进 pages/settings/index 带 `focus=expiry`、navigateBack 后 filterText 仍「已过期」/实际一致 | qa1-run.log、qa1-tc202-home-filtered.png、qa1-tc202-settings-expiry.png | PASS | — |
| F9.7/A16 四快捷 | 主理人冒烟 4/4 + 本批复核 | 模拟器真实点击 | 主理人 `.quickitem.q-*` 4/4；本批复用 q-ledger、q-add 两条链（TC-203/204） | 预期直达新增页/实际一致 | t003-chief-checks.md、qa1-run.log | PASS | — |
| F9.8/A12~A15 抽屉五模块 | 主理人冒烟 5/5 + 本批抽屉进入 | 模拟器真实点击 | 主理人逐行往返 5/5；本批 A1-pre 经抽屉 expiry 进首页；390 抽屉截图 | 预期五行进各根页返回回总览/实际一致 | t003-chief-checks.md、qa1-vis-drawer-390.png | PASS | — |
| F9.2/A24 内容块顺序与范围 | TC-206~208（视觉）+静态 | 目视+静态 | 375×2图+390×2图逐图目视 + overview wxml 静态（无百宝箱概览/长列表/全部物品区/7日条/评分环） | 预期按 F9.2 五块顺序/实际一致 | 本文件视觉判定节；qa1-vis-overview-390.png | PASS | — |
| F9.3/A25 记账聚合 | TC-project-210 | 模拟器真实渲染 | 种子 10+20 分支出/10000 分收入/昨天 50 分 → 总览读取 | 预期 ¥0.30/¥100.00/今日 3 笔、无净额/实际一致 | qa1-agg-run.log、qa1-a25-ledger.png | PASS | — |
| F9.3/A26 待办聚合与状态迁移 | TC-project-210 | 模拟器真实渲染 | 种子今日2/逾期1/无日期1/未来1/完成1 → 断言 2/1；翻转 t1 done 再渲染 | 预期 2/1→完成后 1/1（现算）/实际一致 | qa1-agg-run.log、qa1-a26-todo.png | PASS | 完成/撤销的模块内 UI 交互归 todo F-03（本批经存储态翻转验总览现读） |
| F9.3/A27 体重聚合与单位 | TC-project-210 | 模拟器真实渲染 | 种子 0/1/多条（同日两条）+ kg→斤 | 预期 0条无假值、1条隐藏差值标上次、多条取今日最新 67.3kg/−0.2、斤 134.6/−0.4/实际一致 | qa1-agg-run.log、qa1-a27-weight.png | PASS | — |
| F9.4/A28 四卡查看按钮 | TC-project-210b | 模拟器真实点击 | 逐个真点 4 个 `.ovview` | 预期各到模块根页 navigateTo 压栈、返回回总览、查看物品清筛选（filterText=全部）/实际一致 | qa1-a28-viewbuttons.log、qa1-a28-view-items-home.png | PASS | — |
| F9.5/A29 单卡失败态 | TC-project-205 | 模拟器冷启动 | 写坏待办键 `not-json-corrupted{{{` → simulator_refresh 冷启动 → 断言仅待办卡 todoError=true 且渲染 err-t 无 ovmain-v；删键再刷新恢复 | 预期仅待办卡失败、无伪装 0、其余卡正常、恢复后正常/实际一致（失败文本「待办概览读取失败」） | qa1-phase2-run.log、qa1-tc205-overview-todo-fail.png、qa1-phase3-run.log、qa1-tc205-overview-restored.png | PASS | 注入方式=存储写坏+真实冷启动（任务书指定）；主库损坏分支（loadError）另有单测与既有验收 |
| F9.5/A30 总览现算不残留 | TC-205 恢复段+TC-210 | 模拟器真实渲染 | 完成/删除/种子切换后总览重读均现算；删除验证品后 itemActive 归 0 | 预期旧数字不残留/实际一致 | qa1-agg-run.log、qa1-tc204-run.log | PASS | — |
| F9.6 埋点边界 | 静态 | grep | overview/index.js 无 track 调用（仅注释说明不上报 home_view） | 预期无新增埋点/实际 0 命中 | 本文件静态核对节 | PASS | — |
| F9.7/A17 来源返回与草稿 | TC-project-203 | 模拟器真实操作 | 记账新增页填 12.5 → 语音入口（缺密钥 toast「需密钥」不跳转，B4.1 既定行为）→ navigateTo 设置 → back 两次 | 预期表单金额保活、两次返回成功/实际一致 | qa1-run.log、qa1-tc203-*.png | PASS | 识别页缺密钥「去设置」按钮不可达（语音入口缺密钥只 toast 不跳转、capture 页需密钥才可达）→ 按派发简报既定兜底经 navigateTo 验保活机制本体；expiry 语音识别完整链路归 expiry F-02 |
| F9.8/A5 抽屉关闭出口 | 主理人冒烟+本批 A20 | 模拟器真实点击 | 主理人验证往返；本批连点开关单实例 | 预期不叠加/实际一致 | t003-chief-checks.md、qa1-agg-run.log | PASS | Esc 键盘出口（有键盘环境）与读屏焦点归 A33/A14 真机项 |
| 保质期底栏任务书行（T-project-003 完成标准） | TC-201/202 | 同上 | 同上 | 同上 | 同上 | PASS | — |
| 去设置保活任务书行 | TC-203 | 同上 | 同上 | 同上 | 同上 | PASS | — |
| 模块根页为栈底任务书行 | TC-204a/b | 模拟器真实操作 | 快捷进新增页（栈内无首页）→ setData 填表真点保存 → reLaunch 落首页栈=[home]；原生「返回首页」胶囊截图可见 | 预期 reLaunch 分支落首页/实际一致 | qa1-tc204-run.log、qa1-tc204-home-stackbottom.png | PASS（a 段） | **TC-204b 原生胶囊点击=NOT-RUN**：胶囊为平台原生导航层，automator/CLI 无法触达；机制有平台行为依据（home/index.wxml:19 注释）+ 截图可见；手工点击可验 |
| 单卡失败任务书行 | TC-205 | 同上 | 同上 | 同上 | 同上 | PASS | — |
| A19 跨日重算 | — | 可控时钟 | 无时钟注入能力 | — | — | NOT-RUN | 解除：真机改系统日期或时钟注入工具；今日=2026-11-14 的当日口径已在 A25/A27 覆盖 |
| A31 7日条在 home 不在总览 | 静态+截图 | 静态+目视 | home wxml 有 weekstrip（总览无）；TC-204 截图含 7 日条（今天反白/过去虚线删除线已过/未来实线—） | 预期位置正确/实际一致 | qa1-tc204-home-stackbottom.png、本文件静态节 | PASS | 端点计数算法归 C-2 [闸]（既有 selfcheck） |
| A32 演示数据标记 | N/A（生产） | — | 生产不渲染演示标记（i18n/index.js:635 注释即决策记录）；原型侧标记在 prototype/index.html 存在 | 原型验收项，生产不适用 | 本文件静态节 | N/A | 依据：T-project-003 任务书「生产不渲染演示数据标记」+ i18n 注释；评估人 QA，依据 F-01 A32 原型验收范围 |
| A33 可访问树/读屏/热区 | 部分 | 静态+截图 | aria-label 实测可读（fab=添加物品）；44×44 热区归 minicheck 既有闸 | 静态可核部分一致 | qa1-run.log（aria 读值）、minicheck 六闸 | NOT-RUN（读屏树） | 解除：真机读屏（iOS VoiceOver/Android TalkBack）独立验收 |
| B 批0 遗留（v4↔v5 往返落盘） | TC-project-209 | /tmp 隔离副本 node | 段1 v4(1a00e72) 在 v5 数据 load+save → 写回 15 键含 defaultTool:null；段2 v5(9b19494) 读该盘 load+save → 恰 14 键无残留，业务值逐值无损 | 预期残留由白名单丢弃/实际一致 | qa2-v4v5-roundtrip.log | PASS | — |
| A20 连点 | TC-210 | 模拟器真实点击 | 连点模块按钮/关闭/快捷 | 预期不叠加不重复导航/实际一致 | qa1-agg-run.log | PASS | 查看按钮连点未单测（同机制） |
| A13/A14/A15 抽屉焦点管理 | — | 键盘/读屏 | 无键盘环境注入能力 | — | — | NOT-RUN | 解除：真机/开发者工具键盘模式人工验证 |

## 改动覆盖

| 改动文件/行为（T-003 diff 同因组） | 对应TC/方法及选取依据 | 当前版本实际结果/原始证据 | 缺口或有据N/A |
|---|---|---|---|
| app.json（overview 提首/删 tools/删 tabBar） | TC-205 前置（两次冷启动）、静态 | 冷启动均落总览；app.json 无 tabBar 块（主理人核） | 无 |
| custom-tab-bar 改造+首页引入 | TC-201/202 | fab→add(from=fab)、设置→focus=expiry、navigateTo 压栈、返回保活 | 无 |
| 13 处 switchTab 清零 | 静态（主理人 t003-grep-zero-hit.txt）+ 本批全链路导航（TC-201~205/210） | 全仓零命中；所有跳转实际走通 | 无 |
| overview 重写（4 件套） | TC-205/206~210 + A28 | 失败态/四查看/四快捷/抽屉/聚合例子全部实测 | A19 跨日、A33 读屏 NOT-RUN（无工具能力） |
| 底部导航机制（返回胶囊） | TC-204a/b | reLaunch 分支+胶囊截图 | 胶囊点击 NOT-RUN（平台层不可自动触达） |
| tools/{minicheck,mutation-check} 重锚 | 主理人六闸（npm test 585/585、mutation-precheck 661/661） | 主理人实跑全绿（本批未重跑全量，无源码变化） | 引用 9b19494 同基线证据，无影响 |
| B 项：storage 白名单收窄 | TC-209 隔离复跑 | 往返落盘无残留、业务无损 | 无 |

预期迁移：无（本批未翻转任何既有预期）。测试自修一处：TC-202 复位断言原期望 filterText=""，实际页面语义为「全部」（home/index.js filterTextValue 对 all/all 输出「全部」），按当前实现语义修正期望为「全部」——非弱化断言（主断言「筛选设置→返回保留」不变）。

## 缺陷台账

| BUG-ID | 现象/复现依据 | 归属 | 责任人 | 状态 |
|---|---|---|---|---|
| （无） | 本批未发现产品缺陷。测试侧自修 2 处（见上与 TC-204 前置：continuousMode 默认 true，l2 baseDb 同因，非缺陷） | — | — | — |

## 当前结论

- PASS 21 / FAIL 0 / BLOCKED 0 / NOT-RUN 4（A19 跨日、TC-204b 胶囊点击、A33 读屏树、A13~A14 键盘焦点）/ N/A 1（A32 生产）
- 修复尝试与失败归属：无实现修复；TC-204 首跑失败=测试前置缺失（continuousMode），自修后同链路通过，不计实现失败
- 本次必需验证是否满足：是（QA批1 范围内必需项全 PASS；NOT-RUN 项均有明确解除条件且非本批必需）
- 待复核旧证据：无（无源码/需求变化）
- 下一步：交主理人汇入 handoff；视觉逐图判定与 AC 表供 WF3 三审引用；真机项（胶囊点击/读屏/跨日）归独立验收

## 供下游引用的原始证据定位

- run-id / 执行人 / 时间：qa-batch1 / QA（测得全）/ 2026-11-14 04:05~04:35 Asia/Shanghai（日志时间戳为 UTC）
- 源码基线 / 实际运行构建 / 核查依据：9b19494（工作区干净）/ 同基线编译（simulator_refresh 重编译）/ git status 干净 + 冷启动页面与基线一致
- 预期来源：project prd F9.1~F9.8、F-01 A24~A33 与 §六 关键规则例子（独立数值例子）、data-model.md §5.2、T-project-003 完成标准
- 原始证据完整性：全部日志/截图/快照在本目录；qa1-run.log 含 phase1 前 4 步（后因 TC-204 前置中断，TC-204 之后由 qa1-tc204-run.log 单独完整记录）；qa1-vis-overview-390.png 首拍含当时残留验证品（1件），残留删除后重拍的同名文件为干净基线版（两张均为真实证据，判定采用重拍版）
- 真实交互时点：全部点击/输入为模拟器真实元素事件（automator Element.tap/input 与 CLI automation 通道）；setData 仅用于表单灌值（l2 既有口径）；toast/弹窗确认用 mockWxMethod（已 restore）；存储写入仅用于夹具/损坏注入（任务书指定方法），业务断言均经页面真实渲染读取
- 冻结边界：本目录文件为本批冻结证据；模拟器最终状态=总览页、库与待办键还原基线（qa1-agg-run.log「还原完成」行）

## 切片交接

- 已得结果：见回链总表；无未计整条 PASS 的部分断言（TC-204b 单列 NOT-RUN）
- 当前角色/页面：模拟器留 `pages/overview/index`，自动化端口 9420 保持开启（后续任务可 automator.connect 或 CLI 继用）
- 弹窗/在途写/副作用：无未确认弹窗；无在途写；测试数据已精确还原（主库逐字节一致、待办键删除=基线空态）；快照存 qa1-tc204-db-snapshot.json
- GUI/进程释放回执：未 quit 未关项目（约束遵守）；automator 连接已断开，开发者工具窗口保留
- 下一动作：主理人消费本记录；T-project-004 起设置页任务可继续用同一模拟器会话
