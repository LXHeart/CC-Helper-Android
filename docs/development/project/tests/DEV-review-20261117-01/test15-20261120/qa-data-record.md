# TEST15-DATA-FIX-01 QA 数据组回归回执

执行人 /root/qa_test15_intake，2026-11-20 07:54–08:20 +08（原日志时点为准），周期DEV-review-20261117-01。**本席六BUG限定开发回归PASS，适用功能断言完成；不代表15BUG全完成、三审认可或③独立验收通过。** 不改docs/testing状态。本次无生产修改、无新依赖/lockfile、无全量mutation或全仓六门槛。

## 输入、版本与运行边界

- 需求：project/expiry/ledger/weight 2026-11-16-4、todo/kit 2026-11-06-3；architecture v2.1/data-model v2.0；TEST15契约v1.0（IF06v2/IF04v2/IF09v1/IF01v3/IF05v2）。Q-TR-001不改，本轮只验合法数组内损坏。
- 最终8生产文件manifest：mini-data-code-baseline.json，aggregate a46292b979949a0dd014f435dd050c509efe4b25a04c953fdc413a1049d4e560。首/尾verify无漂移，末qa-data-source-verify-end.log。实际完整相关源基线qa-data-source-baseline.json（206项，aggregate 53fd63a508c1eb421a62e4e36dd55b60733a6047bd146b66a8b2b2ffa5be74db）；qa-data-source-preservation.json证明与作者最终输入一致。
- QA改动6测试文件：qa-data-test-files.json/baseline.json，aggregate 240f5733860720a57cab5bc0c20fa9372834f9e43781164f5d79bfc5bdb6c172；正式运行测试及夹具16项qa-data-run-baseline.json，aggregate d068cdec20fab0c6ebb7e93ee97e66b9891e6ddbbc8ea2acd043ce2537cdd016。本批diff qa-data-tests.patch，5原文件逐字保存在qa-data-before-tests/。不把已有Git脏改动算本席新增。
- Node v22.22.3；官方CLI0.3.11/Codex equal/loginExpired=false、免CLI token；已存在automator0.13.0/9420、SDK3.18.0；实际工程miniprogram。无新进程/重装。N=2不再委派。
- 真实模拟器元素query→tap/input、页面栈和存储新读；合成业务库，wx持久化故障/隐私授权成功/剪贴板/reportEvent/网络边界受控。无真实AI/剪贴板外发/遥测后台接收，无真机结论。
- 运行构建绑定：最终磁盘manifest固定→官方simulator_refresh原件→同项目A/B/C行为（非仅refresh算PASS）。qa-data-g2-*-runtime-code、qa-data-b-alert-runtime-code的toString实际只含IDE包装器，**不证明catch源码正文**，此前检查点“最终运行代码”措辞限定为包装器原件；最终catch由DATA-B06当前真实页面模块+实际队列hold/fault测试确认，原生证实接线/结果。
- Git index与initial-index.patch完全一致：qa-data-index-check.json。包磁盘2026-11-19-evidence-closure-v1，角色热加载unknown。

## 改动覆盖、AC与BUG回链

| BUG/源AC/P-ID | 改动行为 → TC（对应③原TC） | 实际方法与断言 | 原始证据 | 结果/限制 |
|---|---|---|---|---|
| todo001 / todoF07错误表、projectA29 | todo-store/index错误传播 → DATA-A01/A02（017/009/010） | pure/mixed实际总览和列表错误；合法空/裸数组/dueISO null/空串兼容，重试新读 | target-green-attempt4；a-pure-overview/list、g1-todo-error、g1-write-refused | PASS；不以纯函数normTasks等于存储资格 |
| todo002 / todoF07-AC03/05、expiryF07-AC04/12、TP导出 | todo.js/export完整性 → A03（025/008） | App与独立真实出口mixed无产物，同page修源成功；pure/mixed两公开构造器拒绝；12键/updatedAt/隐私 | native-a-attempt1、g1-app/independent-*-boundary；A03；export-backup既有测试 | PASS；隐私缺失/拒绝/throw与分享由影响集AD011/012验证，非真实授权UI |
| todo003 / todoF01-AC20/a2、projectA29/IF06 | decodeRaw/mutate拒写 → A01/A02/A04（044/003/010/013/014/015/019/024） | 损坏源公共mutate两动作fn0/write0/raw exact/cold；代表实际旧行完成拒写；合法新增hit1失败→同页保存→完成→cold；既有清理/撤销/维护影响 | native-a、g1-complete-boundary；21新测；impact167与A2影响17 | PASS；公共准入同因不把不可达坏源UI强走为已执行；合法状态路径由既有测试回归 |
| expiry003 / expiryF06-AC01/a3、projectA29/a4、OF01/02 | alerts/storage/home/alert → B01–07（047/031/024） | 普通/终局各native hit1→不再扫描阈值写→cold原位；再扫描成功；用户写fail/成功交错、false/throw/reject/counters、重复仅1提示、维护拒扫、notify/dnd/ack/restore/all，最终两消费者catch | native-b-attempt1/result、g2-*-failed/second-write/cold-read、b-alert-final-settled；target21；迁移51 | PASS；永久介质/真机容量未验，故障为异步受控外部边界 |
| expiry001 / expiryF07-AC04/a3、IF01/05 | exportBackup真实主库新读 → C01/C02/C03（025/008/009/017） | 金额/date同page5352两拒后修同id第三成功，各main读3/复制1/业务写0/完整12键/旁账exact；前写-导出-后写顺序及维护中途拒产物无死锁 | native-c/result、c-amountFen/date-*-boundary；C01–03；A2 maintenance | PASS；真实修坏日期编辑入口由剩余ledger任务验，本段只测试外部修源证明重读 |
| expiry004 / expiryF05-AC04、DoD57、AD010/013 | track按白名单才计数 → C04（024） | mixed真switch首fail事件0→成功唯一三字段且UI/raw false；hold0、items getter不可访问、恶意fields不注入；reportEvent throw仍render，第二写/cold false；原同意窗口影响保留 | native-c、c-toggle/event-throw-*-boundary；C04；impact review-cr1-session/review-cr3-state | PASS；不证明远端收到 |

上表文件名均加本目录qa-data-前缀；正式新TC位于miniprogram/tests/review-test15-data.test.js，迁移与既有影响保留原测试名。视觉范围独立见qa-data-visual.md：本批可见状态PASS，历史原型模板差异/全还原不冒签。

## 组合闭合与观察时点

| 组合/初态 | 动作和必需返回/新读 | 完成事实 | 限制/剩余 |
|---|---|---|---|
| A 损坏todo、合法主库 | pure/mixed总览→todo错误；App设置同page两出口重试；缓存列表行源变坏后完成；原页重试 | raw/产物计数/数据状态每步新读；A合成冷读后恢复原快照 | 没有把setData或callMethod当作实际点击 |
| A 合法待办 | 真实新增首write失败→同新增页仍在/原任务1条→第二保存唯一新id→原列表完成→cold | 写failHit1、raw目标done=true、旁task保持 | 不在链中seed重置 |
| B 普通与终局分别合法items | home扫描fail→未重入home经overview/todo到settings阈值15→cold overview新读→home再扫→bell alert | 两支failed/second/cold items exact，真实重试位持久；另alert自身独立finalscan写1/提示1 | 不用mixed不可达hit0证明回滚 |
| C 金额/date两个参数 | 同settings页面每次实际导出→两拒→外部改同id→第三按钮成功 | page5352始终同实例，各main3；副作用仅受控clipboard1，业务写0 | 无需cold掩盖同页恢复 |
| C mixed统计 | 同switch失败/成功/事件throw，阈值第二动作后cold | UI/raw/事件同一次提交观察；items exact，cold false | hold/items getter为Node边界断言，真开关接线为模拟器 |
| 原AD同意/清理/撤销 | 已有A2/CR1/CR3真实页面方法+异步wx/modal回调；取消/失败/成功各回到要求实例 | 167影响+17A2全通过，既有确认与返回断言保留 | Node页面方法级，不称原生确认弹窗全跑 |

## 实际执行与预期迁移

命令均从项目根执行，日志为stdout+stderr原件。各批只跑所列文件；不存在本轮全量门槛结论。

| run/实际命令 | 结果/退出 | 原始日志 |
|---|---|---|
| node --test miniprogram/tests/review-test15-data.test.js miniprogram/tests/review-a2-pages.test.js | 38/38 PASS，exit0；新21+影响17 | qa-data-target-green-attempt4.log |
| node --test miniprogram/tests/storage-queue.test.js miniprogram/tests/export-backup.test.js miniprogram/tests/alerts.test.js miniprogram/tests/alerts-muted-dnd.test.js miniprogram/tests/cr007-cr008-alerts-persist.test.js | 51/51 PASS，exit0 | qa-data-migration-attempt2.log |
| node --test miniprogram/tests/todo-store.test.js miniprogram/tests/todo.test.js miniprogram/tests/t-todo-001-pages.test.js miniprogram/tests/review-a1-storage.test.js miniprogram/tests/review-cr1-session.test.js miniprogram/tests/review-cr3-state.test.js | 167/167 PASS，exit0 | qa-data-impact-attempt1.log |
| before/miniprogram复制临时目录，仅叠当前测试，同新21条 | 3PASS/18FAIL，exit1；原症状及新合同区分见迁移表 | qa-data-target-before-attempt3.log；qa-data-target-before-run.json指向副本 |
| node E/qa-data-native-a.cjs；b.cjs；c.cjs（三次串行，E为本目录） | 三段PASS/exit0 | qa-data-native-{a,b,c}-attempt1.log，各result.json |
| node E/qa-data-visual-probe.cjs | 第二次exit0，元素尺寸/截图/恢复 | qa-data-visual-probe-attempt2.log |
| node --check新测试；git diff --check仅6测试文件 | exit0 | qa-data-final-mechanical-checks.json；未声称全工程check |

有效当前有限自动执行合计256PASS/0FAIL/0cancelled/0skip（38+51+167，不叠加被替代attempt1）。27行逐项旧预期迁移见qa-data-migration.md，不删除旧业务预期。历史方法失败完整保留；新增测试仍须审C复核，不自签已认可。

## 本轮结算、未验范围与交接

- 六BUG开发回归6PASS/0FAIL/0BLOCKED；fix_attempt_id=TEST15-DATA-FIX-01。本次未确认源码有效修复失败，initial-before红不扣修复次数；旧CR/升级不重置。2次测试方法/转写错误及1次视觉观测错误见迁移表，不当产品失败。
- 当前有限送验的必需功能断言已满足；总项目开发完成条件仍未满足：其他BUG实施、正式最终工程门槛、C/S/T/评审官和③复裁按root总计划。不得把这些阶段称已完成。
- 不适用：云/服务器鉴权/支付/订阅消息，无本批能力变动，沿架构N/A；真机容量/真实授权UI/遥测后台/AI、全项目多屏视觉/旧AD016/017、Q-TR-001/S1保持各原状态，不因本席PASS升级。
- 原库快照qa-data-private-original.json权限0600，只存存在位/原字节；不打印或外发。最后qa-data-end-restoration.json：K6 exact、extra exact、pending0、hook undefined、maintenance null、overview单栈；原analytics=true，为避免真实上报，原字节恢复后受控reportEvent下readOnly reload+逐键新读，**原库未cold启动**。合成analytics=false库已cold验证。
- GUI/CLI/SDK控制器全部disconnect，无本席在途写/待确认/未知副作用，无本席后台服务；原IDE/9420保留。最终只读核页已在恢复原件，随后不再操作。操作权交回root；本席停止写入后可派后续实施。
- 证据冻结：qa-data-a/b/c-runtime.jsonl分别是对应检查点快照；qa-data-end-runtime.jsonl为最终活动日志冻结。完整附件见qa-data-evidence-index.json；私密快照排除交付附件索引。

## 历史检查点（保留原时序，以上最终范围优先）

## 检查点 A（2026-11-20 08:06:57 +08）

PASS：DATA-A01/A02 与原生A。pure/mixed总览及列表错误；双出口mixed拒绝、同页恢复成功；缓存行遇坏源真实完成拒绝且写0/raw exact；合法新增首写fail命中后同页第二保存成功，完成后cold仍done。原件 qa-data-native-a-attempt1.log、qa-data-native-g1-result.json、qa-data-g1-*、qa-data-a-pure-*、qa-data-a-legal-failed-add.json。源码8项最终manifest verify PASS。

定向新测16/16；before副本同测2PASS/14FAIL（qa-data-target-before.log，至少命中G1错误态、G2回滚/消费者、G3新读、G6事件抛错原症状；不会把通过项算红例）。旧测迁移51/51；影响集167/167。它们不替代原生。

恢复 qa-data-a-restoration.json：K6/extra exact、hook undefined、maintenance null、overview单栈、控制器disconnect，原IDE保留。A运行日志冻结 qa-data-a-runtime.jsonl。剩余B两扫描及最终home/alert、C两日期/金额同页新读与mixed统计、迁移记录/manifest/视觉。QA继续持有操作权。

## 检查点 B（2026-11-20 08:12 +08）

原生B PASS：qa-data-native-b-attempt1.log / qa-data-native-b-result.json。普通/终局各真实home扫描failHit1，随后未扫描直接阈值15成功，cold items exact，再home重试持久成功。已真实点击bell到alert页；另在home准备合法终局源，由真实bell触发alert自身扫描，主写1/提示1、finals1/muted0、raw handledAt已落。最终onShow/render运行代码保存在qa-data-g2-*-runtime-code及qa-data-b-alert-runtime-code。

DATA-B01–07及C新增边界定向扩展：qa-data-target-green-attempt3.log 38/38（本批21条 + 既有review-a2-pages17条），含内部false/throw/reject计数回滚、两用户写交错、重复实际提示一次、最终home/alert回调hold/隐藏/catch、维护真实clear拒扫、ack/restore/all。notify/dnd已在51迁移套件保留原业务断言。attempt2 36PASS/2FAIL原件保留：B05等待两tick未到journal后删除屏障，未释放clear污染下条B07；方法错误，改为有界等待目标held事实，未改业务预期或生产，attempt3通过。

恢复qa-data-b-restoration.json及冻结runtime：K6/extra exact、无hook/maintenance，overview单栈，disconnect；QA继续持GUI。剩余C原生新读/开关、最终文档与视觉，不重跑A或无影响套件。

## 检查点 C（2026-11-20 08:12:49 +08）

原生C PASS：qa-data-native-c-attempt1.log / qa-data-native-c-result.json。same settings page5352分别bad金额、bad日期两拒→修同id源第三成功，各main reads3/clipboard1/业务写0/12键，旁账exact、todo updatedAt123、隐私字段排除。mixed关闭首fail hit1/事件0/原UI与raw true→同页成功恰1三字段事件/false；再开启后reportEvent throw关闭仍UI/raw false，真实阈值15第二写与cold保false/items exact。hold期间事件0与禁止items读取/恶意payload覆盖由DATA-C04的外部异步边界验证，未冒称真实平台后台收件。

恢复qa-data-c-restoration.json、qa-data-c-restore-boundary.json：K6/extra exact，pending0，hook undefined/maintenance null、overview单栈，控制器disconnect。继续仅最终证据/视觉，不重复A/B/C链。

更新后的新测before共21条，3PASS/18FAIL；两导出和mutate已拆独立红例，C01改为先按原场景加载坏源再两拒，原版精确失败在第三恢复成功断言；qa-data-target-before-attempt2.log保留。它不是第二次实现失败。

最终方法加固（08:22 +08）：新测drain从storage.load改为commitInternal空事务排空，避免读盘覆盖掩盖内存回滚污染。未改生产/预期；只重跑受影响定向38条，qa-data-target-green-attempt4.log仍38PASS，before同版qa-data-target-before-attempt3.log见原红。

最终机械核验qa-data-final-mechanical-checks.json：source/test/run三manifest均PASS，QA测试syntax/diff-check exit0；无QA Node控制器，原IDE9420继续监听。当前席位结束、GUI/CLI操作权释放给root。
