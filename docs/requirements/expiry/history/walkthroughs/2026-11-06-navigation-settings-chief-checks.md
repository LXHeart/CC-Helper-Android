# C-014 主理人收口核对

当前状态：2026-11-06-3源/离线已冻结，作者与工程检查完成；独立初审与修订1定向复审均完成。工程通过不代表整体验收通过。

## 用户请求与交付映射

| 用户项 | 当前决定/规则源 | 制作后核对范围 |
|---|---|---|
| 1 录入/设置/统计只留返回 | D-205，project导航、ledger F02/F05/F06 | 总览快捷与模块入口两来源；反复渲染没有第二个总览，子页/中心/模块根返回层级正确 |
| 2 加备注弹窗 | D-206，ledger F02 | 0/50字、修改/清空、完成只回表单、取消/遮罩/Escape保原值，金额与分类保持 |
| 3 待办按钮居中 | D-207，todo F01/F02，设计底栏规范 | 内容区与按钮文字居中样式；375/390实际画面缺证单列，不以样式代码声称目视通过 |
| 4 设置研究与误跳 | D-208/D-210，project/各模块设置需求 | 各模块→定位分组→业务子页→中心→真实来源；筛选/月份/草稿；清空后引用合法 |
| 5 保质期整体优化 | D-209/D-211，expiry F01～07 | 筛选空态/长内容、添加草稿及连续录入、详情编辑删除/失败、分类、提醒返程、组合备份/全量清空 |

## 既有检查的适用范围

生产与共享core不变，基线指纹在 /tmp/cc-helper-navigation-settings-expiry-20261106-before/protected-production.json。源/离线需要一致；项目selfcheck/minicheck/DoD/变异锚预检及数字登记在冻结后按实际影响核对，不启动全量mutation或真机L3。作者和独立评审各自证据分别署名，不能混计。

## 能力缺口

历史file:入口安全拒绝来源C010:23，本轮未重试或绕过。没有真实入口点击/当前截图/设计师目视，因此完整行为与视觉均不得仅凭静态或隔离DOM给PASS；平台真机能力缺证沿原记录，未代填L3。

## 当前冻结输入与工程结果

源15110行，SHA-256 `a0e91357c28b4c8f72d3874bba09ca4e7b5385bf808cc451b2d9f6064df0be22`；离线SHA-256 `12b118b8078baab4856a35e88f98e6501be9808a5722953ad06741602ce70ab9`。主理人全文核读分析/设计/作者报告，源与离线应用JS逐字一致，239项生产/core指纹不变，80条当前handoff链接均可定位。

| 检查 | 实际执行者/结果 | 证据 |
|---|---|---|
| 作者连续序列 | 原型席17/17，主理人核读日志 | [日志](2026-11-06-navigation-settings-check.log) |
| 新语义判据负例 | 原型席3/3捕获，非全量变异 | [日志](2026-11-06-navigation-settings-negative.log) |
| M68/M69/M125锚 | 原型席正例3/3、负例3/3捕获；保持原缺陷意图 | [日志](2026-11-06-navigation-settings-anchor-check.log) |
| selfcheck | 主理人最终exit0 | [日志](2026-11-06-navigation-settings-chief-selfcheck-final.log) |
| minicheck | 主理人最终exit0 | [日志](2026-11-06-navigation-settings-chief-minicheck-final.log) |
| DoD覆盖 | 主理人最终exit0，无阻塞 | [日志](2026-11-06-navigation-settings-chief-dod-final.log) |
| 变异锚预检 | 主理人661/661可用、0死锚；未跑全量mutation | [日志](2026-11-06-navigation-settings-chief-precheck-2.log) |
| 数字登记 | 主理人最终--check无待同步 | [日志](2026-11-06-navigation-settings-chief-docnums-final.log) |
| 生产测试只读复核 | 主理人573/573通过，生产文件未改 | [日志](2026-11-06-navigation-settings-chief-tests.log) |
| 产物与范围 | 主理人逐脚本一致/239保护文件一致/80链接有效 | [JSON](2026-11-06-navigation-settings-chief-file-check.json) |

首轮检查保留原日志：selfcheck开始时数字同步仍在进行，读到旧行数，最终已串行重核；另escapeHTML实测25，PRD与selfcheck注册从23改25、M125错误样本26同步。minicheck首次出现既有CR-002真实定时器测试失败；当前同一生产输入单独复跑573/573以及最终minicheck通过，无生产代码修补，不把首次失败隐藏。M68清空默认分类与M69导出告知锚因本轮语句变化失配，已针对性维护并负例验证。上述均为同次制作后的必要登记/判据维护，产品源未变，不计产品自动修订。

本周期独立初审一次宿主并发限制中断，其他席位停写后接续同一初审；不把已启动视为完成，结论待独立报告。

## 修订1最终交付

当前原型2026-11-06-4、需求/设计2026-11-06-3。源15144行，SHA `857dab7ca86b3f038c0e4ecc4fb8854b1413585257e576d72887e3aba6e8018d`；离线SHA `1ab91e5383d4c4765390acee1f29715f1c422713cab2adbba440afbc566ce8ac`。主理人核应用JS逐字一致、239保护文件不变；见[最终文件核对](2026-11-06-navigation-settings-revision1-chief-file-check.json)。

独立round2主理人已全文消费：R-NSE-01～06在源码/隔离逻辑层关闭，原14/14+独立影响10/10；需求PASS，真实行为/视觉及既有平台缺证保留，总评NOT-VERIFIED。作者17/17、19/19另署名。无新实证阻塞，不启动修订2，预算1/2。

修订后工程最终按依赖串行完成：数字同步收敛、selfcheck exit0、minicheck exit0、DoD exit0、预检661/661；[总结果](2026-11-06-navigation-settings-revision1-chief-final-results.json)及其日志为当前依据。未跑全量mutation。DoD80旧极简DOM缺querySelectorAll导致待办API未初始化，新产品正确阻止其导出；原型席只适配该检查的合法四模块夹具与finally还原，保留原JSON/CSV/同构/无CSV断言，新增Blob实际字段与失败不可下载检查；[M116正负判据](2026-11-06-navigation-settings-revision1-dod80.log)成功，产品未变。M320首次工具作用域/helper错误已归档并修复，最终正例PASS负例CAUGHT。

当前所有专业席已停写、启动命令均退出，无待消费回传。五模块handoff、README、根handoff、C014沟通及唯一恢复点一致；未提交推送部署。下一步仅按当前版补允许能力下真实入口与视觉证据，或处理用户新增反馈。

末次文件核对：116条本轮恢复/交接/证据链接无缺失，git diff --check通过。各模块现有AC行数expiry83、ledger107、todo116、weight131；ledger前快照实数100+新增7=107，修正主理人交接草稿误沿旧摘要101算成108的计数，不改任何AC。
