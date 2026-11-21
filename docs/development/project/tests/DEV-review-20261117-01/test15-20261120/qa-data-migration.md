# TEST15-DATA-FIX-01 测试预期迁移

QA /root/qa_test15_intake；2026-11-20。依据技术契约v1.0、IF09 v1/IF01 v3及原源AC，不把作者实现当预期。

只改5个既有正式测试：alerts.test.js、alerts-muted-dnd.test.js、cr007-cr008-alerts-persist.test.js、storage-queue.test.js、export-backup.test.js；新增review-test15-data.test.js。完整本批测试diff见qa-data-tests.patch；旧字节qa-data-before-tests/。

迁移前当前生产源码：qa-data-old-before.log=51条，24PASS/17FAIL/10cancelled。取消是runner状态，不算10条产品失败。迁移attempt1机械编辑将测试标题字符串中的调用示例机械替换为含未转义双引号的await表达式，导致SyntaxError，原件保留；恢复该测试标题后attempt2=51PASS/0FAIL/0cancelled。旧storage反向交错成功持久/阈值回滚/冷读不重复全部保留。

| 原测试名 | 原执行→新执行 | 原预期/时点 | 新预期/时点 | 独立依据 | 保留义务/迁移理由 |
|---|---|---|---|---|---|
|CR-007 · 静音物品的新档位**照常置位去重位**（档位到达/去重记录 与 是否发通知分离）|FAIL→PASS|同步扫描返回后立即观察持久位/归档/UI，部分直接把预览送提示|等待onSettled ok后检查同一业务结果，页面onShow/render完成后检查提示；同步Array外形新增断言|IF09 §3(1,5,6,7)；expiry F06-AC01/a3及DoD13/16|原notify/dnd/归档/去重/角标业务预期未变，只改观察时点或从预览改已提交结果|
|CR-007 · 已终局归档（handledAt）的物品同样不产生普通提醒|FAIL→PASS|同步扫描返回后立即观察持久位/归档/UI，部分直接把预览送提示|等待onSettled ok后检查同一业务结果，页面onShow/render完成后检查提示；同步Array外形新增断言|IF09 §3(1,5,6,7)；expiry F06-AC01/a3及DoD13/16|原notify/dnd/归档/去重/角标业务预期未变，只改观察时点或从预览改已提交结果|
|CR-007 · 「恢复提醒」后**不补发**静默期间越过的档位，到达新档位才再提醒|FAIL→PASS|同步扫描返回后立即观察持久位/归档/UI，部分直接把预览送提示|等待onSettled ok后检查同一业务结果，页面onShow/render完成后检查提示；同步Array外形新增断言|IF09 §3(1,5,6,7)；expiry F06-AC01/a3及DoD13/16|原notify/dnd/归档/去重/角标业务预期未变，只改观察时点或从预览改已提交结果|
|CR-008 · 退出时段后：下一次扫描**补提示恰好一次**并归档，之后不再重复|FAIL→PASS|同步扫描返回后立即观察持久位/归档/UI，部分直接把预览送提示|等待onSettled ok后检查同一业务结果，页面onShow/render完成后检查提示；同步Array外形新增断言|IF09 §3(1,5,6,7)；expiry F06-AC01/a3及DoD13/16|原notify/dnd/归档/去重/角标业务预期未变，只改观察时点或从预览改已提交结果|
|CR-008 · 提醒页 `render`：免打扰期间不弹终局 toast、挂起物品留在「已停止提醒」分区；退出时段后补弹并归档|FAIL→PASS|同步扫描返回后立即观察持久位/归档/UI，部分直接把预览送提示|等待onSettled ok后检查同一业务结果，页面onShow/render完成后检查提示；同步Array外形新增断言|IF09 §3(1,5,6,7)；expiry F06-AC01/a3及DoD13/16|原notify/dnd/归档/去重/角标业务预期未变，只改观察时点或从预览改已提交结果|
|扫描：一次**只发一条**提醒（取最紧迫档位），越过的档位**一并置位、不补发**（§5.6）|FAIL→PASS|同步扫描返回后立即观察持久位/归档/UI，部分直接把预览送提示|等待onSettled ok后检查同一业务结果，页面onShow/render完成后检查提示；同步Array外形新增断言|IF09 §3(1,5,6,7)；expiry F06-AC01/a3及DoD13/16|原notify/dnd/归档/去重/角标业务预期未变，只改观察时点或从预览改已提交结果|
|跨档打开（5 天 → 3 天 → 1 天）**不漏档、也不重复**（§5.6 / §7.4）|FAIL→PASS|同步扫描返回后立即观察持久位/归档/UI，部分直接把预览送提示|等待onSettled ok后检查同一业务结果，页面onShow/render完成后检查提示；同步Array外形新增断言|IF09 §3(1,5,6,7)；expiry F06-AC01/a3及DoD13/16|原notify/dnd/归档/去重/角标业务预期未变，只改观察时点或从预览改已提交结果|
|提醒总开关关闭 → **不弹提示**，但 `alerted` **照常记录**，重开**不补发**（DoD 13）|FAIL→PASS|同步扫描返回后立即观察持久位/归档/UI，部分直接把预览送提示|等待onSettled ok后检查同一业务结果，页面onShow/render完成后检查提示；同步Array外形新增断言|IF09 §3(1,5,6,7)；expiry F06-AC01/a3及DoD13/16|原notify/dnd/归档/去重/角标业务预期未变，只改观察时点或从预览改已提交结果|
|终局提示**恰好一次**：先别提醒过 + 已过期 → 提示一次并归档（DoD 16）|FAIL→PASS|同步扫描返回后立即观察持久位/归档/UI，部分直接把预览送提示|等待onSettled ok后检查同一业务结果，页面onShow/render完成后检查提示；同步Array外形新增断言|IF09 §3(1,5,6,7)；expiry F06-AC01/a3及DoD13/16|原notify/dnd/归档/去重/角标业务预期未变，只改观察时点或从预览改已提交结果|
|归档后（`handledAt`）：不再出现在提醒中心、**不计入任何统计卡**（DoD 16）|FAIL→PASS|同步扫描返回后立即观察持久位/归档/UI，部分直接把预览送提示|等待onSettled ok后检查同一业务结果，页面onShow/render完成后检查提示；同步Array外形新增断言|IF09 §3(1,5,6,7)；expiry F06-AC01/a3及DoD13/16|原notify/dnd/归档/去重/角标业务预期未变，只改观察时点或从预览改已提交结果|
|CR-007 · 首页 onShow 真实路径：静音物品跨档不进 toast，toast 件数 = 铃铛角标 = 仅正常物品|FAIL→PASS|同步扫描返回后立即观察持久位/归档/UI，部分直接把预览送提示|等待onSettled ok后检查同一业务结果，页面onShow/render完成后检查提示；同步Array外形新增断言|IF09 §3(1,5,6,7)；expiry F06-AC01/a3及DoD13/16|原notify/dnd/归档/去重/角标业务预期未变，只改观察时点或从预览改已提交结果|
|CR-008 · 探针 FINAL_IGNORES_DND 期望行为：免打扰期间 `home.showScanTips(alerts.scanAll())` 不弹、内存与磁盘均无 handledAt；退出后补提示恰好一次并落盘|FAIL→PASS|同步扫描返回后立即观察持久位/归档/UI，部分直接把预览送提示|等待onSettled ok后检查同一业务结果，页面onShow/render完成后检查提示；同步Array外形新增断言|IF09 §3(1,5,6,7)；expiry F06-AC01/a3及DoD13/16|原notify/dnd/归档/去重/角标业务预期未变，只改观察时点或从预览改已提交结果|
|CR-008 · 提醒页重复进入：免打扰期间多次 render 始终挂起（无 toast、无横幅、留在 muted、磁盘无 handledAt）；退出后恰好一次|FAIL→PASS|同步扫描返回后立即观察持久位/归档/UI，部分直接把预览送提示|等待onSettled ok后检查同一业务结果，页面onShow/render完成后检查提示；同步Array外形新增断言|IF09 §3(1,5,6,7)；expiry F06-AC01/a3及DoD13/16|原notify/dnd/归档/去重/角标业务预期未变，只改观察时点或从预览改已提交结果|
|CR-008 · 通知关闭：终局既不提示也不归档（机会不丢）；重开提醒后补提示恰好一次|FAIL→PASS|同步扫描返回后立即观察持久位/归档/UI，部分直接把预览送提示|等待onSettled ok后检查同一业务结果，页面onShow/render完成后检查提示；同步Array外形新增断言|IF09 §3(1,5,6,7)；expiry F06-AC01/a3及DoD13/16|原notify/dnd/归档/去重/角标业务预期未变，只改观察时点或从预览改已提交结果|
|CR-007/008 · 跨日推进：静音物品 T7→3→1→0→E 全程 0 条普通提醒、角标 0，到期当天终局恰好一次，去重位连续落盘|FAIL→PASS|同步扫描返回后立即观察持久位/归档/UI，部分直接把预览送提示|等待onSettled ok后检查同一业务结果，页面onShow/render完成后检查提示；同步Array外形新增断言|IF09 §3(1,5,6,7)；expiry F06-AC01/a3及DoD13/16|原notify/dnd/归档/去重/角标业务预期未变，只改观察时点或从预览改已提交结果|
|exportBackup：L1 导出产物生成异常 → 失败退出（reason = exportFailed），不得抛未捕获异常|FAIL→PASS|cache null即exportFailed，即使真实盘健康|先真实新读：健康盘恢复成功；非法JSON盘mainReadFailed且原文不变|IF01 v3 §4；expiry F07-AC04/12|原缓存预期不再适用，保留结构化异常/拒绝义务|
|CR-002（r1）：用户写失败回滚不得丢掉在飞窗口内扫描置位的去重位（反向交错）|FAIL→PASS|扫描同步即改共享alerted/handledAt|同步返回外形保留，共享位仍原值；用户A失败后扫描重算成功落盘，cold去重和阈值回滚断言保留|IF09 §3明确指定旧storage-queue迁移；project A29|删除不安全实现预期，业务正控仍执行|
|CR-002（r1）：终局归档（handledAt）在同样的反向交错中不丢失|CANCELLED→PASS|原有效业务断言保留|恢复前序屏障后完整执行原断言|IF09 §3，testing取消不算FAIL|前序同步共享置位断言先失败，hold未释放造成runner取消；不是这10条已执行失败|
|CR-002（r1）：仅扫描发生（无其他写者）→ 去重位必须落盘（冷启动后不得重复提醒）|CANCELLED→PASS|原有效业务断言保留|恢复前序屏障后完整执行原断言|IF09 §3，testing取消不算FAIL|前序同步共享置位断言先失败，hold未释放造成runner取消；不是这10条已执行失败|
|CR-015：主键成功写入 → `_corrupted` 副本按约定删除|CANCELLED→PASS|原有效业务断言保留|恢复前序屏障后完整执行原断言|IF09 §3，testing取消不算FAIL|前序同步共享置位断言先失败，hold未释放造成runner取消；不是这10条已执行失败|
|CR-015：主键写入失败 → 副本必须保留（它可能是唯一线索，绝不能提前删）|CANCELLED→PASS|原有效业务断言保留|恢复前序屏障后完整执行原断言|IF09 §3，testing取消不算FAIL|前序同步共享置位断言先失败，hold未释放造成runner取消；不是这10条已执行失败|
|CR-015：副本清理失败 → 不撤销已成功的主保存、不谎报已删（留痕），下次成功保存重试删除|CANCELLED→PASS|原有效业务断言保留|恢复前序屏障后完整执行原断言|IF09 §3，testing取消不算FAIL|前序同步共享置位断言先失败，hold未释放造成runner取消；不是这10条已执行失败|
|CR-002（复审）：A 的写在飞期间 B 入队 → B 不发起写；A 失败回滚后 B 基于回滚态成功 → 无分叉|CANCELLED→PASS|原有效业务断言保留|恢复前序屏障后完整执行原断言|IF09 §3，testing取消不算FAIL|前序同步共享置位断言先失败，hold未释放造成runner取消；不是这10条已执行失败|
|CR-002（复审）：真实 setTimeout 回调在飞期间入队的新写同样排队（不与在飞写并发）|CANCELLED→PASS|原有效业务断言保留|恢复前序屏障后完整执行原断言|IF09 §3，testing取消不算FAIL|前序同步共享置位断言先失败，hold未释放造成runner取消；不是这10条已执行失败|
|CR-001 / D-221：clearAll 删除在飞时的新 save 被拒绝；完成后新提交才可保存|CANCELLED→PASS|原有效业务断言保留|恢复前序屏障后完整执行原断言|IF09 §3，testing取消不算FAIL|前序同步共享置位断言先失败，hold未释放造成runner取消；不是这10条已执行失败|
|CR-002/CR-015（复审）：损坏副本写（writeCorruptedCopy）在飞期间清空 → 清空必须排队等它完成，副本不得在「已清空」之后落地|CANCELLED→PASS|原有效业务断言保留|恢复前序屏障后完整执行原断言|IF09 §3，testing取消不算FAIL|前序同步共享置位断言先失败，hold未释放造成runner取消；不是这10条已执行失败|
|CR-015（复审）：save(db, quiet, {keepCorrupted:true}) 成功后副本保留；之后的正常保存才按约定清理|CANCELLED→PASS|原有效业务断言保留|恢复前序屏障后完整执行原断言|IF09 §3，testing取消不算FAIL|前序同步共享置位断言先失败，hold未释放造成runner取消；不是这10条已执行失败|

## 新回归与方法自修

- 新21条实际业务/队列测试：当前qa-data-target-green-attempt4.log中21条全PASS（另17条A2影响回归）。before源码副本运行同测试qa-data-target-before-attempt3.log=3PASS/18FAIL/0取消；G1读状态、两导出及普通mutate分离捕获，G2失败位/完成提示，expiry001在坏源缓存两拒后第三次仍失败，expiry004null件数抛错。新增IF09 callback和IF01读取屏障在旧实现不存在时仅证明新契约差异，不把每个18红都称独立旧缺陷。
- C01初版在健康缓存后改坏源，旧版首拒即失败；为精确重现③同页恢复，将坏源先readOnly reload后再两拒/修源第三次。预期未弱化；新旧两版日志均保留。
- 新测扩展attempt2：B05仅等2个tick尚未到删除屏障，断言早发，未结束clear污染B07；改为最多30个tick等held确有值。原始36PASS/2FAIL保留，attempt3 38/38。属于方法/清理时点问题，生产零改。
- 视觉probe初轮wx.createSelectorQuery全局无页面scope得到null，未修改业务；finally已恢复。第二轮用已存在automator元素size与页面scrollTo补观察。
- 未删除或跳过任何原业务测试；未改变项目固定门槛、全量测试/变异配置。审C尚未独立复核本迁移。

- 最终drain排空从load改为空内部事务，避免读取正常磁盘掩盖共享内存污染。用例预期不变；定向attempt4=38PASS，before attempt3按同一最终测试重新捕获；仅这组受影响，A/B/C原生及其余套件不重复。
