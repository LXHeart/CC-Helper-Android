# TEST15 六闸首段阻塞与下一席最小修复包

2026-11-20，QA /root/qa_test15_intake。root要求本段收齐问题后释放席位；本文件仅提出后续判据，**未修改tools/minicheck.js或mutation-check.js，未修改生产源码**。原失败日志/退出码均保留。本段六命令已运行完，当前4项PASS、2项FAIL，工程验证未完成。

## 已确认源码规范阻塞

**BUG-TEST15-GATE-01：体重非空列表新增按钮热区尺寸仍有rpx声明。**

- 关联：weight-002 / F02-AC22新增入口、project UX-A-05/R-0、`TEST15-FIELDS-FIX-01`。这是已送验源码的有效新增阻塞，记录失败事实，具体修复尝试计数由root裁定，不把其他门禁方法失配一并记为源码失败。
- 实际文件/行：`miniprogram/pages/weight/list.wxss:45`，`.list-add` 同行有 `width:88px !important` 及 `min-width:88rpx`。既有88px宽度使本次模拟器实测88×44，仍违反“可点类height/min-height/min-width/width不得用rpx”的明确规则；不把规范失败误报为此次实际触区已经小于44。
- 预期来源：`docs/requirements/project/prototypes/ux-spec.md:1466` UX-A-05，R-0判据说明在约1016行；`qa-fields-record.md` TF09对应新列表入口。派发限定本次新增控件必须满足适用设计规则。
- 复现：`node tools/minicheck.js`；原件 `qa-gates-04-minicheck-run1.log`，188检查176PASS/12FAIL中的UX-A-05；同日志UX-A-01/06为PASS。
- 修复归属：mini。建议仅把该min-width改成合适px固定约束/去掉冗余rpx，保88px既定宽度和44px高度、页面可达性与滚动返回。QA不预判具体实现，不降低UX-A-05规则。
- 回归：mini交新源码manifest；按实际样式影响核UX-A-05/01/06和新增按钮同态可读/可点/尺寸，既有业务与原生链按无影响依据复用；需额外原生则由root再分配GUI。

## minicheck十二项逐项归属与拟议等价判据

基线469项 `78d838633393587f823440025d0d1e64786b3b6e1da2815b23b7d3f36bfabc35`；10:46:28.087–10:47:02.669 +08，exit1，188已开始/176PASS/12FAIL。完整实际检查名和首错误已抽为 `qa-gates-minicheck-run1-failures.json`。没有跳过/取消机制，不将失败后的原断言未执行算已覆盖。

以下10项IF09相关检查，以及i18n解析项，须由root后续明确授权QA维护；本段不实施。各项全部旧业务断言保留，在真正提交完成时点判断，反控在隔离副本进行。

| # / 实际检查名 | 当前锚点/实际失败 | 独立依据 / 归属 | proposed等价判据及必要反控 |
|---|---|---|---|
| 1 L1 单测**至少覆盖八组口径**（日期引擎 / 三组取 min / 组约束 / 档位去重 / 导出往返 / schema 迁移 / 提醒扫描） | tools/minicheck.js:535/552；正则要求scanAlerts到scanAll距离≤4000，迁移测试加等待/回滚用例后失配 | DoD12/13/16原覆盖意图；TEST15数据正式测试已实际运行。属于结构锚过窄 | 在实际提醒测试文件/用例中确认三个扫描入口及位/实际持久断言，不依赖跨无关全文4000字符邻近；反控移除提醒扫描相关测试或关键扫描入口必须红，不能只无界放宽正则 |
| 2 i18n 键完整性（**按作用域**绑定命名空间：L 到底指哪个 ns 要判出来） | :1408/1437–1451；todo/index.js:714 `messages=i18n.ns("todo").toast`被绑定到todo根，误报messages.loadFailed/saveFailed | 字典实际为todo.toast.*；原“按所属作用域核键”规则不变，测试解析方法 | 绑定记录namespace及点式子路径、按最终子对象查使用键；保函数/方法作用域重置和无原型map；反控缺子对象/缺键/错namespace必须红，不能把messages别名豁免 |
| 3 提醒扫描入口 `scanAll()` 必须**同步**（页面把它当同步对象用） | :1568/1580；要求函数体直接`return {`，当前委托`return scan(true,true,onSettled)` | IF09 v1同步外形保持，允许实现内部委托；结构误判 | 通过受控真实模块调用确认非Promise、alerts/finals为数组且可立即length/map；完成回调另候，不要求字面语法。反控Promise返回/缺数组必须红 |
| 4 埋点的**「使用数据」开关 / 数据未就绪**必须真的不上报（DoD 36 / DoD 51 / DoD 62 · 不变量 5） | verifyReadPrerequisites :2205–2237；连续同步scanFinals期待1→0，现同步预览可相同 | IF09 §3第7点明确“同步重复可同预览，出队完成只一次”；IF05真实read准入 | 维持initializing/ioError零写/零事件/零终局反控；新读后收齐两个真实完成结果并核一次提示/持久位，重复同步只核数组外形/不污染内存。反控两次实际提示或坏前置仍写/报应红 |
| 5 首页 `home_view` **只在数据就绪并完成首次渲染后上报一次**（DoD 47 / 不变量 9：加载态 ≠ 空态） | :2811；resolveReady后立即读取，0事件 | IF09 §3第6点完成后render/report；原DoD47顺序不变 | 保早期事件0；完成真实队列后恰1事件且report动作晚于列表setData；去掉render/提早report/重复report反控必须红 |
| 6 提醒中心空态**按原因分叉**：已关闭提醒 / 全部已静音 / 真的没有（DoD 18 / DoD 44） | :2842；仅core.setDB+onShow/resolveReady即断言，emptyKind空 | IF05夹具必须实际read；IF09回调再render | 每分支真实reader建立准入、原页面入口、等待完成；保notifyOff/muted/normal文案及数量旧断言，不直接render(true)。删分叉/谎报全有效反控红 |
| 7 「先别提醒」是物品级临时抑制：角标与提醒中心 −1，物品仍在列表与统计卡，且**可撤销**（DoD 14 / 15 / 17） | :4121；旧syncCommit/内存夹具+renderBoth后同步判待处理1得到0 | IF05/IF09+DoD14/15/17；旧共享对象同步桩不代表新队列 | 两页面共用实际storage/core对象、实际read、真实commit/扫描后等待；保角标/待处理/统计不删物品/恢复/全部既有分支。ack不减或restore不恢复反控红，防换core副本假绿 |
| 8 到期终局提示：**恰好一次** + 归档后不计入任何统计卡、默认折叠「已处理」（DoD 16 / 37） | :4279；onShow/resolveReady后立即toast期望1实0 | IF09完成后确定提示，DoD16/37不变 | 两次进入分别完成队列才观察；保首toast含名、handledAt、各统计排除、折叠和重进不重复。取消归档/重复提示反控红 |
| 9 埋点口径剔除示例数据：`item_count` 与 `home_view` 三态计数都不含示例件（DoD 42） | :4331；ready即找home_view不存在 | IF09完成时点；DoD42样本与阈值不变 | 完成队列后取实际事件，保demo确为临期/过期正控及所有计数断言。取消demo过滤反控红 |
| 10 修改阈值后：**统计卡 / 状态胶囊 / 列表内容**同步重算（DoD 9 / §5.1） | :4737；旧syncCommit/多模块别名夹具；返回onShow后实仍0,0,2 | IF09 §3第6点“刷新展示提交确定状态”；DoD9用户返回重算要求不变 | 用同一实际reader/队列跨设置与home；阈值真实保存结束再返回、扫描完成后观察0,1,1及卡片/筛选；保再改回7/列表数量等全部断言。返回不render或不重算反控红，不把“同步”解释为跳过异步存储 |
| 11 r29 · 小程序端 home_view 必须带 unread_count【§12 / §1.5 分母】 | :5727；ready即断言report数量1实0 | IF09完成时点，原埋点字段契约不变 | 等扫描完成后实际report恰1、unread_count为正确number；删字段反控红 |
| 12 UX-A-05 · 热区单位断言（禁 rpx，改 px）：可点类的热区尺寸属性不得使用 rpx | :约9090起；weight/list.wxss:45 min-width88rpx | 明确源规范；**生产责任**，BUG-TEST15-GATE-01 | 保原门禁判据；mini修控件后按实际diff回归，禁止豁免该类或删断言 |

## mutation-precheck五失配

10:48:24.236–10:49:08.741 +08，exit1；661总量、656锚可用、5失配、0不唯一、0缺文件。命令仅`node tools/mutation-precheck.js`，未设缓存读开关，内部仅以MUTATION_EXPORT导出清单、现场计算计数；**不是完整变异执行**。日志含嵌套selfcheck既有DOM stub异常/故障注入日志，结论按退出码及最终预检表，不能当实际浏览器错误结论。工具会写系统临时目录的锚值缓存，未改仓库输入。

| ID / tools/mutation-check.js位置 | 原锚目标/原业务反例 | 漂移原因 | 后续拟保持的反例 |
|---|---|---|---|
| M191 / :1429 | alerts.scanAll旧函数直接组对象；故意改Promise | IF09已委托scan并加onSettled | 新函数同入口返回Promise，必须由同步外形守卫抓到；产物可解析 |
| M209 / :1574 | track中删除payload.item_count的旧omitItemCount行；故意泄露计数 | 已改白名单许可才计算，并与omitItemCount共同前置 | 针对analytics_toggle故意带计数/读取items，保DoD51隐私反例；不能仅移除冗余omit导致仍被白名单挡住的无效变异 |
| M212 / :1602 | home ready回调紧接旧注释；把report提前到加载态 | 回调新增可见性/version检查 | 在同onShow同步加载态插入report，必须触发早报守卫；不改变故障意图 |
| M263 / :1982 | track对象字面量item_count过滤demo；故意不滤demo | 当前改为条件内payload.item_count赋值 | 新赋值中的filter故意包含demo，必须击中计数守卫 |
| M280 / :2105 | home同步scanAll后render两行；故意移除render | render已在完成回调里 | 只移除完成回调render，保扫描和其他行为，必须抓到返回未重算 |

后续维护仅在root批准后改锚/对应方法，并保原红、可解析性和目标守卫反控。若需定向真实mutation，应另由root授权具体子集与唯一owner；当前预检FAIL不代表5条已执行后漏网，也不得记成661变异全量失败。

## 续跑与释放

已完成optimize：28 PASS/0 FAIL，exit0；不弥补上述两闸失败。下一步root先派mini修rpx，再唤QA处理获准门禁迁移与受影响验证。本轮新增正式测试迁移、历史脚本维护和root计数文档均已独立留证；生产/契约基线仍保持。原生恢复沿09:57:49.863有效回执，本段从未连接IDE或冷启原库。
