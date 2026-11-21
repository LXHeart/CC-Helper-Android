# TEST15 数据组六BUG · QA送验简报

派发人：root；周期 DEV-review-20261117-01 / TEST15，D-223；本简报在作者回执与基线齐备后生效，不作为已经启动或通过的证明。

## 范围与责任

- 项目 `/Users/LXH/claude/CC Helper`，包 `/Users/LXH/.codex/skills/fused-mp-dev-team`，唯一恢复入口 `docs/requirements/WORKING-CONTEXT.md` C-021。
- 用户指定 N=2 含root，全树最多一活动子席，禁止再委派。QA为本段测试/证据和GUI唯一负责人，生产源码只读。不是独立③验收，不改 `docs/testing/`。
- 处理 todo001/002/003、expiry001/003/004 六项修后验证。余9BUG仍在总范围，留待下一实施段。本段不启动全量mutation，不先跑全仓六门槛；正式工程门槛排在全部源码变更后。
- 你不是工作区唯一人员。保护既有脏工作树和暂存，不撤销他人修改，不commit/push/reset/stash。可写 `miniprogram/tests/` 本段正式回归、证据目录 `docs/development/project/tests/DEV-review-20261117-01/test15-20261120/qa-data-*`；必要测试工具修改先报清具体差异，不改依赖/lockfile。
- 首次真正送验的 attempt 与作者基线由root活动记录登记；沿旧CR/升级事实，不以新简报清零。

## 精确输入与版本

E = `docs/development/project/tests/DEV-review-20261117-01/test15-20261120/`。

必读：E/qa-intake.md 对应六行与§3/5/6；`tasks/T-review-001-test15-contract.md` v1.0 §2.1/3/4/5/6；E/mini-data-receipt.md 的最终diff/manifest与未覆盖边界。需求按intake源AC定点阅读，原始③证据只读。包 testing/review/runtime/visual 采用当前磁盘2026-11-19-evidence-closure-v1；角色实际热加载版本仍unknown。

初始红例源码为 E/before/，输入清单 E/initial-files.json、E/initial-baseline.json（264项，4dca28ae…）；作者最终代码以其回执所列显式manifest/verify命令为准，不能只用HEAD9000bd6。QA新增测试另纳自身文件清单和输出基线。不得通扫全历史、大原型或i18n；按AC/view/函数锚点定位。只有遇确切依赖时扩读。

契约勘误已由root确定：§4.6“按现有pending防重”对settings现状描述不准确；本批没有新增按钮pending义务，验证已有队列串行及本次新读合同。其余条款有效。开发最后给home/alert完成消费者补了本地render异常catch，验证须绑定这个最终版本。

## 分段工作与退出

先固定测试记录中“改动文件/行为→TC/方法→期望→实际证据”。优先建立小而有区分力的正式回归，原反例在before源上红、最终源上绿；只对本次缺陷与可达影响加测试，不镜像生产实现。红例源码副本在临时目录运行，绝不覆盖当前工作区。旧同步/缓存预期失败需逐项保原日志，记录原预期→源AC/契约→新预期→正控，不能仅按作者意见迁移。

自然检查点A：G1原pure-null/mixed损坏→错误而非空、普通mutate/callback/write均拒绝且raw exact、双出口无删减成功；合法裸数组/dueISO null与空串兼容；合法新增/完成公开入口及故障后第二动作/cold。坏源拒写hit0与合法写故障hit1分开。不把全部普通动作都强行走不可达坏源UI；存储公共入口覆盖同因拒写，代表性原生链验证接线。

检查点B：G2普通/终局扫描本身fail→不再扫描→无关阈值写→cold保原位；反向用户写fail→扫描成功仍成立；false/throw/reject回滚与队列不锁死、重复扫描只实际提示一次、维护拒写及正常notify/dnd/ack/restore/all按diff回归。补实际 `alert/index` 页面完成回调刷新/提示接线（作者尚未验证），home也须最终catch版本适用证据。合成items合法以确实命中扫描失败；mixed不可达不可冒充回滚通过。

检查点C：App同页bad金额/date两拒后修源第三次成功，逐次主库目标键新读而非只todo读数，零业务写/完整12键/隐私排除；独立todo出口恢复同页新读。统计mixed关闭首fail/hold事件0→成功恰1且UI/raw false，payload唯一白名单，无items计数访问；事件抛错仍完成页面更新，第二写与cold保false。原AD010/013同意窗口影响回归保留。

每个自然检查点先发结论、原件定位、当前资源和剩余项，再继续本段同一任务；遇源码反例先保最小复现并报告，独立可继续项照常。方法失败先诊断，不无界重复原生导航或扩建证据框架。必要用例无法操作时明确具体方法/前提/最低替代边界，不把剩余全部挂起。

最终本段回执 `E/qa-data-record.md`，附测试迁移表、原始红/绿日志、改动覆盖/AC回链、原生与视觉证据、实际源码/测试版本和限制；各BUG为开发回归PASS/FAIL/BLOCKED，不代替三审/裁决或改③open。完成最小交接并释放后结束席位；root再派其余9BUG实施。

## 环境与数据恢复

实际工程 `/Users/LXH/claude/CC Helper/miniprogram`；官方CLI `/usr/local/bin/wechatide` 0.3.11，clientName Codex，已核versionRelation equal/loginExpired false/免令牌；官方MCP当前未暴露。现有automator0.13.0/9420、SDK3.18.0，保留IDE服务。继承的是能力事实，不是当前页面；取得操作权后只读新核实际项目/页/构建。工具按包wechatide指南及本地wechatide技能文档使用。

作者交回概况：K6+extra已恢复exact、hooks清除、无在途/待确认/未知写、overview单栈；具体结束时点以mini回执为准。原库analytics=true，禁止为了“cold恢复”触发实际遥测；先私密0600快照存在位/原值，在受控reportEvent下恢复原字节+只读reload+逐键新读，完成后卸hook。原库不冷启动与合成analytics=false可冷验分列。不得输出私密值/密钥，不作真实AI/相册/远端上报。

页面与视觉：沿 `prototype/index.html`、project/todo设计方向/令牌精确错误态/导出态及home/alert/settings对照，实际读图才签视觉结论。原型已有布局差异由作者报告，按本批改变范围判定，不扩全项目重设计。

资源所有权含所有CLI/GUI/CUA读取与收尾，root不同时操作。段末完整回传当前页、业务快照恢复、hook与在途清空、控制器退出及服务保留；无法证明恢复则明确阻塞和下一步，不假称释放。源码缺陷交mini、契约冲突交架构，QA不改生产；旧AD016/017边界与Q-TR-001、S1及OBS另队列保持原状态。
