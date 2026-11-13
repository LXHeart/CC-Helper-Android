# 2026-11-05-3 程序级总览隔离验证

- 周期：`2026-11-05-app-overview`；依据 C-011 / D-194～D-198，当前需求 project F-01 A1～A33（停用号不执行）。
- 唯一入口：`prototype/index.html`；离线产物：`prototype/dist/保质期管家-原型.html`。运行方式为本地打开现有入口或离线文件；本席未打开浏览器。
- 初审主稿（修订前历史基线）：15222行；SHA-256 `df4bc6ce9ed4fbe9754c98e7a703cfa965e76b600d94e01dfe380bfa014c606d`。主稿已交主理人供独立评审，后续评审修订另记，不将此证据自动沿用到变化后的版本。
- 设计落实：左上模块按钮与左侧抽屉、独立四快捷、物品/今日记账整宽、待办/体重并排、统一演示标记、各自空态与失败、查看按钮均按-3设计简报实现。设计师未目视当前稿，本席无截图；375×812 / 375×667目标画布均为视觉NOT-VERIFIED。

## F-ID → AC-ID → view / 状态

| F / AC | view-id / 状态 | 本轮证据 |
| --- | --- | --- |
| project F-01 A1/A7/A10/A24 | `project-overview` / `project-overview-quick` / 默认四卡 | VM验证四快捷独立、四概览顺序、无评分/物品长列表/7日条/kit概览；总览底栏为空 |
| project F-01 A11/A18/A28 | `project-overview-summary` → `home` | 物品已过期1/临期1/管理中4，排除已处理；不改旧筛选，查看时清分类/状态并到完整未处理，全部历史在模块内可达 |
| project F-01 A8/A19/A25/A32 | `project-overview-ledger` | 今日0.10+0.20支出为¥0.30，收入/笔数独立，历史与统计月份不混入，长金额完整；空态/跨日与演示标记 |
| project F-01 A18/A19/A26/A28/A30/A32 | `project-overview-todo` → `mp-todo-list` | 未完成今日/逾期分别计数，排除已完成/无日期/未来；查看初始化今天tab；完成/撤销后返回重算 |
| project F-01 A18/A19/A27/A28/A30/A32 | `project-overview-weight` → `mp-weight-home` | 同日取后录入，业务日优先于补记createdAt；kg/斤/lb单位、整数克差；今日/上次+实际日期、单条隐藏差值、无记录不补0 |
| project F-01 A9/A12～A17 | `mp-overview-modules` / 四新增 | 五行管理根页、关闭/遮罩/Esc/返回、Tab循环、焦点回收、背景inert；四快捷直达，取消不写记录、恢复来源；expiry日期子层首次返回保留草稿 |
| project F-01 A21/A30 | 新增 → 模块根 → 四概览 | VM经记账与体重实际保存按钮调用模块状态机、待办完成/撤销API调用后返回，验证新金额/体重/计数。写盘失败与其他模块既有异常未全部专项执行 |
| project F-01 A29 | 三会话概览 / 失败→恢复 | API缺失、坏数组、混入null、2026-02-31等无效日期、weight fault、模块错误表均只失败对应卡，保留查看；恢复后四卡重新读取 |
| project F-01 A31 / C1～C2 | `home` / 7日条 | 7格、前后各3天、当天分桶与过去/未来文字线索沿既有专项检查；总览无重复7日条 |

## 执行与负例

- `node tools/verify-optimize.js`：`/tmp/cc-app-overview-verify3.log`，jsdom26.1.0，27/27通过。A16首次夹具失败为填state后未render导致DOM保存键仍disabled；修正夹具重渲染后继续点击真实模块按钮，原断言未删除或减弱。
- `node tools/selfcheck.js`：`/tmp/cc-app-overview-selfcheck1.log`，业务判据通过；3个失败属于DoD91/103文档行数与登记连锁（index15162→15222、GLOSSARY829→844）。主理人串行同步公共数字并收口，不能把此日志写成全绿。
- `node tools/dod_coverage_check.js`：`/tmp/cc-app-overview-dod1.log`，exit0、无阻塞；保留工具既有非阻塞提示。
- `node tools/export_prototype.js --no-render`：`/tmp/cc-app-overview-export1.log`，970466字节，自包含/L1逐字节检查通过；出口明示跳过渲染、未验证画面。
- `git diff --check`通过；主稿L1未改动。未执行完整661变异；原C-010定向M99/M101/M125/M164结果属于-2历史，不作本轮新增聚合的通过证据。

临时副本目录 `/tmp/cc-app-overview-negatives-20261105`，本轮负例编号只用于本记录，不计入正式M清单或661总量。`results.json`与逐条日志可读；`syntax.json`逐条确认唯一锚与VM Script解析通过。每条只改副本主稿，无公共文档数字闸干扰：

| 负例 | 故障注入 | 有意义击杀判据 |
| --- | --- | --- |
| C011-N01 | 账目集合取消今日过滤、混入历史 | 专项A11整数分/历史与A15跨日 |
| C011-N02 | 把全部未完成任务当今日到期 | 专项A12任务边界与A15跨日 |
| C011-N03 | 同日体重误取最早记录 | 专项A13业务日/createdAt排序 |
| C011-N04 | 日期往返验证无条件通过 | 专项A14混坏日期失败隔离 |
| C011-N05 | 总览恢复expiry底部条 | 专项B7总览底栏为空 |
| C011-N06 | 三会话卡读取失败改成ready+假0 | 专项A14坏数组应为失败状态、不能静默过滤后显0 |
| C011-N07 | 支出每笔错误多加1分 | 专项A11整数分汇总与A16模块保存后的真实金额 |
| C011-N08 | 已完成任务混入到期集合 | 专项A12已完成排除与A16完成后的计数变化 |

八条均exit1且由上表判据捕获；每条唯一锚打上、源码仍可解析。完整摘要另见`/tmp/cc-app-overview-negatives-final.log`；恢复副本后`restored.log`为27/27、exit0。没有把语法崩溃、文档数字漂移或外部错误算作击杀。N01/N07对应账目日期与金额、N02/N08对应无日期与已完成排除、N03对应体重排序、N06对应读取失败不假0，覆盖主理人要求的四类新增聚合有效性检查。

## 模拟限制与未验证

原型不连接真实接口。expiry沿现有本地物品状态；ledger/todo/weight为独立会话演示数据，模块内操作后总览下次渲染只读当前数组。评审工具默认折叠，可从外框「评审工具与场景说明」及各模块走查面板进入场景/重置；不作为产品概览的一部分。

真实浏览器行为、像素布局、截图视觉、读屏/键盘原生表现、375×812/667密度、权限、真实存储与微信真机均未验证。沿用file协议拒绝，不重试、不更换表面或旁路。独立评审结论与用户看稿接受度由主理人另记，VM/jsdom通过不能替代它们。

## 自动修订 1 · R-APP-01（当前冻结稿）

- 版本仍为 `2026-11-05-3`；当前源稿 `wc -l` 为 **15227行**，SHA-256 **`f7068e88220884cc79d8a4298b5cb256bf51676d24f9d835d5612c586f847a31`**。上述初审15222行/27项证据仅描述修订前基线，不代替本节当前结果。
- 修订范围仅总览只读reader、聚合所需字段校验helper及当前D-198注释；模块保存逻辑、`prototype/core.js`与生产`miniprogram/`没有本次修订改动。
- ledger金额限整数 **1～999999999分**，业务日期有效且不晚于本地今日；汇总仍用整数分、另检安全整数，不把每条上限误加到合计。weight复用模块 `inRange` 的 **10000～500000整数克**，记录单位/展示单位为kg、jin或lb，业务日期不晚于今日，排序时间仅接收有效毫秒整数或有效ISO日期时间字符串。todo无日期仅允许`null`或空字符串，拒绝0/false/undefined等误类型，合法未来待办仍保留。
- 仍只校验汇总所需字段，没有扩展为id/分类/标题/source等完整schema校验。损坏时仅对应卡失败，不过滤后显示假0，不修改来源数组；合法空数组继续有效且不seed。对应 project F-01 A2/A18/A19/A25～A30/A32，以及`project-overview-ledger`、`project-overview-todo`、`project-overview-weight`正常/失败/恢复状态。
- 新增专项A17先红后绿：修前 `/tmp/cc-app-overview-r1-negative-before.log` 为27通过/1失败，明确捕获`amountFen=0`被接受；修后 `/tmp/cc-app-overview-r1-verify.log` **28/28通过**。A17覆盖金额和体重合法端点/非法范围与类型、todo无日期形态、未来/失效日期、记录单位、ISO/毫秒排序时间、单卡失败隔离、数组不变与清空恢复不seed；A1～A16等既有路径随同复跑。
- 当前负例重新以冻结稿制作副本：原C011-N01～N08 **8/8捕获**；新增下表7项 **7/7捕获**。15条均唯一锚、全部内联脚本`vm.Script`解析通过，失败均来自业务/结构断言；恢复后 **28/28、exit0**。证据：`/tmp/cc-app-overview-r1-negatives-final.log`及`/tmp/cc-app-overview-negatives-20261105/{results.json,syntax.json,C011-N01.log…C011-N15.log,restored.log}`。这些为本走查临时N-ID，不纳入正式661项变异数；未跑全量变异。

| 新增负例 | 故障注入 | 实际有意义击杀 |
| --- | --- | --- |
| C011-N09 | 金额最小值由1退回0 | A17：`amountFen=0`应为卡失败 |
| C011-N10 | 去掉999999999分上界 | A17：`amountFen=1000000000`应失败 |
| C011-N11 | 体重范围退回任意正整数 | A17：`weightG=1`应失败 |
| C011-N12 | 无日期退回truthy判断 | A17：`dueISO=0`应失败 |
| C011-N13 | createdAt退回直接Date强转 | A17：`createdAt=null`应失败 |
| C011-N14 | 允许未来账目业务日 | A17：次日账目应失败 |
| C011-N15 | 删除体重记录unit校验 | A17：空unit应失败 |

- 仅运行 `node tools/export_prototype.js --no-render`，日志 `/tmp/cc-app-overview-r1-export.log`：离线稿 **971047字节**，SHA-256 **`c1df756e838916001a07ff75cf461b5944c5603a23c39c123e5ed0a5b2c914f3`**，自包含通过；内联L1 SHA1 `8a03bf8133ff5a98b216939f9bdeb596ea54f326`与生产副本逐字节一致。工具显示15228行是split换行计数，本文源稿使用`wc -l`15227口径。
- 当前冻结源已交主理人供同席定向复审；R-APP-01是否关闭以独立复审为准。R-APP-02真实浏览器行为、R-APP-03视觉继续 **NOT-VERIFIED**，无当前版本375×812/375×667截图、设计师目视反馈或像素结论；没有重试或绕过被拒的浏览器能力。原型入口与会话演示/重置限制保持本记录所述。
