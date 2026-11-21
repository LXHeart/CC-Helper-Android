# DEV-review-20261117-01 · 正确性定向复核 1

2026-11-18，挑得细。T-review-001，`fix_attempt_id=CR1-FIX-01`，体重表单追加 `CR-FIX-02`。**C 维度 9 项中 7 项 PASS、2 项 FAIL，新增阻塞 1 个（R-C-010），首轮遗留阻塞 1 个（R-C-005 的状态与计数要求）。** 9 项在修改单明列的具体回归场景上均已取得预期结果。AD001 的修复使一种原本可用的状态无法退出维护。AD005 的撤销时限已修，提交前的完成状态和计数仍违反同一条需求。AD009 的 PASS 限于支持官方移动接口的已测 SDK。[首轮 C 报告](round-1-correct.md) · [修改单及两批送核范围](worklist-round-1.md)

**输入及方法。** 从项目根执行 `python3 /Users/LXH/.codex/skills/fused-mp-dev-team/scripts/baseline_manifest.py --root . --verify docs/development/project/tests/DEV-review-20261117-01/cr2-recheck-baseline.json`，528 个输入一致，`changed_files=[]`，SHA-256 `f582dec19b1ffabf14a2f9ec8077f3d3bb06e6154796d61a9a3fcd589a2d69ed`。与 CR1 的 528 项清单 `46bc3b61…` 逐文件比对，仅 `miniprogram/pages/weight/add.{js,wxml,wxss}` 与 `miniprogram/i18n/weight-data.js` 有变。下表未受这四个文件影响的模拟器证据沿用 CR1。体重全清从最终代码重跑，原生体重表单另查 CR2 同版本记录。[最终清单](../../tests/DEV-review-20261117-01/cr2-recheck-baseline.json) · [第一次修复清单](../../tests/DEV-review-20261117-01/cr1-recheck-baseline.json)

**本席执行。** 从项目根运行 `node --test --test-name-pattern='CR1 AD00[1-9]' miniprogram/tests/review-cr1-session.test.js miniprogram/tests/review-b1-compression.test.js miniprogram/tests/review-b2-collage.test.js`，17 通过、0 失败、0 跳过。另用 Node 运行下列两个边界，通过受控存储回调观察生产入口、页面状态及盘上原文。以下 TAP 编号可在最终 `cr2-gates-02/01-npm.log` 定位。992/992 和六项工程检查取自送核原件，模拟器结果分别注明 QA 或作者来源。[最终 TAP](../../tests/DEV-review-20261117-01/cr2-gates-02/01-npm.log) · [六项工程检查](../../tests/DEV-review-20261117-01/cr2-gates-record.md) · [QA 离线记录](../../tests/DEV-review-20261117-01/cr1-qa-offline.md)

| AD（公共前缀 `AD-DEV-review-20261117-01-`） / 原发现 | C 判定 | 观察、代码与原件 |
|---|---|---|
| 001 / R-C-001 | **FAIL**，原反例 PASS，新增 R-C-010 | TAP 686 验原本可写的库。五键补偿后最后业务读及一次重试读确实失败，期间正确禁写。撤掉故障后重新读盘，返回 `failed`，后续独立写与冷读成功。清前已有坏集合的反例见下。`miniprogram/utils/storage.js:682`。 |
| 002 / R-C-002 | **PASS（C）** | 两个存活设置实例的不同草稿和密码框均在成功全清后变空，从原页直接保存不能把旧值写回。取消全清、全清失败后成功回滚、仅清待办三个分支保留各自草稿。`miniprogram/utils/storage.js:640`、`miniprogram/pages/settings/index.js:565`，TAP 689–692。共同归属的 S 结论由该席给出。 |
| 003 / R-C-003 | **PASS** | 最终版把同一新增页的手选 11 月 10 日、斤重置为当地 11 月 18 日、公斤，重新输入 67.5 后冷读为当天 67500 克。取消、失败及只清待办三种情况保留原选择。`miniprogram/pages/weight/add.js:651`、`miniprogram/tests/review-cr1-session.test.js:81`，TAP 689–692。CR2 QA 在旧实例辅助返回后另证 135.4 斤按所选 11 月 17 日写入 67700 克。该原生例覆盖普通保存及日期保留，全清依据前述 Node 例。 |
| 004 / R-C-004 | **PASS** | 两种坏集合分别经总览“查看”的绑定进入对应首页。记账首页/统计、体重首页/列表/统计五处均将错误与合法空区分，健康模块可用，重试新读后恢复，坏原文保留，旧版兼容正控通过。消费者均位于 `miniprogram/pages/`，分别见 `ledger/index.js:189`、`ledger/stats.js:194`、`weight/index.js:191`、`weight/list.js:131`、`weight/stats.js:208`。TAP 698–699、624。路由绑定由 Node 核验，页面及错误卡视觉证据见下。 |
| 005 / R-C-005 | **FAIL**，撤销时窗 PASS，原状态断言仍失败 | 首写挂起时快速撤销无效，提交后 4999ms 可撤、5000ms 到期，连续完成、失败重试及冷读有正控。TAP 700–701、429 及 A1-02。实际“已完成”页会在写成功前提前显示该条和计数，详见下文。 |
| 006 / R-C-006 | **PASS** | 在已完成页撤销、保存期间跨当地午夜，成功后按新当地日分组，A 进入今日页逾期段，B 保留。渲染完成只定位 `#td-row-A` 并发出滚动请求，盘上已恢复未完成。`miniprogram/pages/todo/index.js:615`，TAP 700–701。坐标为受控布局。 |
| 007 / R-C-007 | **PASS** | 压缩、切图在已接受首图且解码未完时重选又取消，原解码仍生效，压缩及九格进入 1/9 次保存出口。真正换图、旧解码迟到及卸载不能复活旧图。`miniprogram/pages/kit/img.js:140`、`miniprogram/pages/kit/collage.js:80`，TAP 648–649、680、685。Canvas 解码时序及相册回调受控。 |
| 008 / R-C-008 | **PASS** | 删除首图 A（100×100）后，默认宽随 B（500×100），导出 500×100。重排导出 500×600，手选宽 250 时导出 250×50，8000/8001 高度分界有回归。`miniprogram/pages/kit/collage.js:151`、`:175`、`:183`，TAP 681–683、661–662。500×100 成品另有作者 SDK `getImageInfo` 读回。[作者原生记录](../../tests/DEV-review-20261117-01/cr1-mini-native.jsonl) |
| 009 / R-C-009 | **PASS（SDK 3.18.0 已支持路径）** | QA 在隔离 IDE 用真实 Canvas 和文件系统，受控相册返回。两批九格分别 8 成 1 败、9 成 0 败，18 个旧 tmp 与 18 个自建目标逐项明确不存在，源图仍可读。第三批离页时保留在途首格，放行后删除第 19 个目标，余格无保存。`miniprogram/utils/kit-img.js:196`、`miniprogram/pages/kit/collage.js:216`、`miniprogram/utils/work-files.js:30`，TAP 684。无 `saveFile` 的平台回收和配额尚无实测。[架构释义第 22 行](../../tasks/T-review-001-cr1-contract.md) · [QA 原始事件第 17、20、24、26、27 行](../../tests/DEV-review-20261117-01/cr1-qa-ide-events.jsonl) |

**🔴 R-C-010（新增，归 AD001，公共存储）　已知坏集合被判为补偿后读盘失败，连独立待办和重新清空都被锁住。**

1. 用 schema 5 主库，将 `ledgerEntries` 设为 `{count:1}`，其余集合及待办键合法。真实 `storage.load()` 得 `state=ok`、`writable=false`、`moduleErrors.ledgerEntries=invalidCollection`。这一状态禁止普通整库写，独立待办仍可写，用户可主动清空。依据为 `docs/development/project/architecture.md:95`、`:114`、`:116`、`:117` 及 `data-model.md:97`、`:99`。
2. 通过 `clearAll()` 发起全清，仅使一次 prefs 删除失败，随即恢复 IO。五个键均补偿到清前原文，日志已移除。后续读均成功，主库及偏好与快照相同。对照修前副本（按 `cr1-before-location.txt` 取址并核对原输入源码 SHA），清空返回 `failed`，维护状态 `ready`，后续普通待办写入成功。
3. 当前基线的同一操作返回 `recoveryRequired/restoreReadFailed`。连续两次 `recoverPendingClear()` 仍返回相同状态，普通待办写拒绝并给 `reason=recoveryRequired`，再次 `clearAll()` 返回 `busy`。该同进程无法经这两个入口恢复原有合法操作。此次未观察到五键数据丢失。

`miniprogram/utils/storage.js:136` 已判断 IO，`:137` 已判断真实读回与快照一致，`:691` 却又要求业务库无任何模块错误，`:693` 将已知受限状态发布为 `restoreReadFailed`。`:738` 的新读重复同一判据，`:757` 又拒绝新的清空。CR1 架构释义第 26–30 行所列正反例以清前可写为前提。建议按清前合法权限恢复已确认的受限状态，继续保护坏主库，同时让独立待办及重新授权清空恢复可用。真正读取失败或原文不等应继续阻断。回归同时覆盖清前健康、清前受限及读回未知三个分支。[修前版本位置](../../tests/DEV-review-20261117-01/cr1-before-location.txt) · [架构释义](../../tasks/T-review-001-cr1-contract.md)

**🔴 R-C-005（首轮遗留，归 AD005，待办列表）　界面在持久化前已将待办列为已完成并计数。** 在最终版只放入一条未完成 A，挂起首笔真实页面完成操作的外部存储写回，切到“已完成”。在途可见 `doneCount=1`、该页实际列表行 `['a']` 和“保存中”，盘上同一条 `done=false`。释放失败回调后页面回到 0，盘上仍为 false。保存中提示和不可点击的快速撤销均生效，提前进入已完成分组与计数仍可直接观察。首轮报告第 29 行已记同一页盘差异。[首轮证据](round-1-correct.md) · [需求第 50、52 行](../../../../requirements/todo/requirements/F-03-完成与撤销.md)

`miniprogram/pages/todo/index.js:558` 在 `persist` 之前应用 `res.tasks` 并立即 `render`。撤销、取消完成在 `:597`、`:636` 也有同序代码，后两条为静态走查。需求明确完成、撤销和取消完成均须写入成功才更新状态与计数。架构第 48 行允许乐观反馈，页面可即时展示“保存中”。建议让列表、分组及计数等成功回调后发布，保留当前从提交成功起算的撤销逻辑。修改单第 27 行明列的时限与在途快速撤销两项均 PASS。若评审官单独关闭时限子项，请继续跟踪原 R-C-005 的状态要求，避免遗漏或重复计数。[修改单](worklist-round-1.md) · [项目架构](../../architecture.md)

**关联证据与未验证项。** AD014–019 归 T，下列仅记录与 C 结论相连的实际覆盖。

| 关联项 | 已核证据 | 边界 |
|---|---|---|
| AD014 / AD015 | AD014 的持续目标读/枚举失败、已知 PRESENT 两种恢复都维持 `outcomeUnknown` 和禁写，直到五键明确缺失，TAP 687–688。AD015 的 QA 模拟器冷启确认旧运行标记消失、同一持久检查点、五键逐项相等、日志已消失且可写，旧金额 12345 分，下一笔待办写后新旧两条均在，其余四键仍相等。见 `cr1-qa-ide-events.jsonl:6`、`:11`。 | AD015 **PASS（隔离 IDE 冷启）**。物理设备介质 NOT-RUN。 |
| AD016 | TAP 689–692 覆盖四个有值旧详情的同实例变化。取消/失败保留，只清待办仅失效待办，成功全清后旧对象找不到。 | 原生账目、待办及全清系统确认/取消均未取得回调，**BLOCKED**。见 `cr1-qa-native.md:11`。 |
| AD017 | CR2 QA 的 IDE API 压栈和返回同一体重表单保留已选日期、单位、输入和备注。 | 系统返回、日期选择器取消、单位系统确认或取消、原生焦点及定位 **BLOCKED**。见 `cr1-qa-native.md:12`、`cr2-qa-record.md:21`。 |
| AD018 / BUG-review-019、020 | 记账/体重错误卡、恢复按钮 184×44 热区有同态记录，总览部分沿用作者早期截图。最终体重表单的三种单位各有唯一可见勾及相应标签，九次读取均匹配。12 个自绘键实点，保存 135.4 斤后仅新增 67700 克且旧记录逐条不变。两项原失败在 `CR-FIX-02` 的指定模拟器场景 **PASS**。见 `cr2-qa-runtime.jsonl` 第 8–36、37–79、96 行。 | 真机输入法遮挡、系统读屏 **NOT-RUN**，其余视觉覆盖由 T 核证。[CR1 视觉记录](../../tests/DEV-review-20261117-01/cr1-qa-native-visual.md) · [CR2 独立回归](../../tests/DEV-review-20261117-01/cr2-qa-record.md) |
| AD019 / 图片实物边界 | 相册拒绝后显示 2 成功、1 失败、6 未开始，原生引导仅一份，确认方法返回后复读 `openSetting=0`。见 `cr1-qa-ide-events.jsonl:102`。 | “去设置”后系统回调 **BLOCKED**。真机相册授权及实际落地、旧 SDK 回收时限和配额、真机内存 **NOT-RUN**。 |

原生证据由原执行人提供，本席未操作 GUI。项目原生平台尚缺的动作保持原状态。AD009 如需给所有支持版本承诺实物清理，当前证据还不足以给出该结论，应按既有架构释义由主理人处理需求适用性。[CR1 QA 原生记录](../../tests/DEV-review-20261117-01/cr1-qa-native.md) · [CR2 QA 原始事件](../../tests/DEV-review-20261117-01/cr2-qa-runtime.jsonl)
