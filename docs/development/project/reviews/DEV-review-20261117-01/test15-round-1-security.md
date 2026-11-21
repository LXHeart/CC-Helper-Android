# DEV-review-20261117-01 / TEST15 第1轮安全审查及旧项技术复核

执行：安全合规审查员「守得牢」`/root/security_test15`；2026-11-20，Asia/Shanghai。结论：**本批新增安全阻塞0项；跨维契约提示1项（R-TEST15-S-001，🟡），需由正确性/契约维度及评审官判定整体影响。AD010/011/012/013本批影响技术复核PASS，保持原关闭边界；AD016/017的历史证据受阻不变。** 不是整个项目绝对安全、平台全通过、③验收通过或评审官关闭结论。

## 1. 隔离、权限与基线

- 项目根 `/Users/LXH/claude/CC Helper`；包根 `/Users/LXH/.codex/skills/fused-mp-dev-team`；cycle-id `DEV-review-20261117-01`，批次TEST15，用户D-223，N=2含root。本席未再委派，未接GUI/CLI/SDK，未访问真实业务存储或外网。
- 派发指定新上下文 `fork_turns=none`；本席可见上下文仅角色/环境/本次简报，没有父会话历史、作者实现聊天或本轮他审观点；未复用作者/他审历史。共享目录只是指令隔离，不是技术互不可见。没有读他审报告、原完整修改单或作者回执。先完成本批独立发现及专项，再读取指定 `tasks/T-review-001-test15-known-security.md` 进行已知问题技术复核；后一阶段不称盲审。
- 磁盘规范包 `2026-11-19-evidence-closure-v1`，角色实际热加载版本unknown。已读SKILL、review/testing/runtime/baseline/documents及orchestration风险矩阵、concurrency；适用简报为 `tasks/T-review-001-test15-review-dispatch.md`。快速记忆检索未采用旧项目结论作为本次事实或依据。
- 只写本报告及 `test15-round-1-security-*` 隔离取证文件；生产、正式测试、工具、需求、契约和QA原件只读。没有stage/commit/reset、重启或结束他人进程。
- 下文 `E` = `docs/development/project/tests/DEV-review-20261117-01/test15-20261120`；`R` = 本报告目录。源码路径相对项目根。所有命令cwd均为项目根。
- 共同冻结清单 `E/test15-review-files.json` / manifest `E/test15-review-baseline.json`，1155文件，aggregate `eb65b56a150d6447f6829852bab20a668c65f25898e6445fa5d0c35e99669808`。**开始与结束verify均PASS、changed_files=[]**；结束原件 `R/test15-round-1-security-baseline-end.json`。完整性池不等于全部通读。
- 本批准确35生产差异 `E/test15-review-production-initial-to-current.patch`，生产manifest aggregate `b6c7aa7a147f76577b5704b3c7352c11c0fc1220eb482ad6ef47ccae006e79cd`。10正式测试差异 `E/test15-gates-tests-initial-to-current.patch`，aggregate `d52836ab5097e6c8b0663a518512e066c4210c038d19f6e246055d8509a76d4e`。工具仅 `E/test15-review-tools-initial-to-current.patch` 的2项。没有把全部HEAD脏diff算成本批。
- 当前输入：architecture v2.2、data-model v2.1、TEST15 contract v1.1，三契约diff `E/arch-close-docs.patch`。源规则沿qa-intake的project/expiry/ledger/weight `2026-11-16-4`、todo/kit `2026-11-06-3`。直接核源A29、expiry F05/F06/F07与PRD§12、todo F07、ledger F01等对应安全条款；15BUG反例/AC映射沿 `E/qa-intake.md`，不是将新结果反写③原BUG。

核验命令：

```sh
python3 /Users/LXH/.codex/skills/fused-mp-dev-team/scripts/baseline_manifest.py --root '/Users/LXH/claude/CC Helper' --verify docs/development/project/tests/DEV-review-20261117-01/test15-20261120/test15-review-baseline.json
```

## 2. 独立发现：逐风险/BUG范围

| 范围 / 依据 | 本次代码与可达保护 | 验证结论及边界 |
|---|---|---|
| todo001/002/003；todo F01-AC20、F07-AC03/05，project A29；IF06v2/IF04v2 | `utils/todo-store.js:185/216`先解码、归一化并比较条数，丢整条即corrupted；公共mutate在业务fn和write前拒绝。`utils/todo.js:729`独立构造器同样拒绝缩短集合；App出口不会把坏源占位当成功信封。 | **PASS（本维）**：DATA-A01–04实跑；pure/mixed null、布尔/空标题等拒写，fn0/write0/raw exact；合法裸数组/dueISO空值兼容和首写失败→独立第二写→冷读保全。已读原生g1-result与对应QA记录：两实际导出入口同页恢复、旧行遇坏源拒写和合法新增失败重试。归一化未丢条的既有字段兼容按本批契约保留，未把其改成全字段零转换政策。
| expiry003；expiry F06-AC01/a3、project A29/a4；IF09v1 | `utils/alerts.js:99`同步仅在深副本算预览；实际pass出队重算，`storage.js:540`快照DB/EVER_ADDED/FAV_HINT_OFF，false/throw/reject均回滚。home/alert只消费完成回调，页面隐藏后迟到提示被版本/可见性拦住。 | **PASS**：DATA-B01–07实跑，包含正常/终局首写故障、用户前序成功/失败交错、重复扫描和维护拒绝。独立解析原生两支failed/second-write/cold-read：items三时点全等，threshold为7→15→15，普通alerted始终空，终局handledAt始终null；不是只信result摘要。原件及脱敏复算见§3。
| expiry001、todo002；expiry F07-AC04/12；IF01v3/IF05v2 | `storage.js:832`在主写队列内直接loadNow，publishReady后校验读资格，再严格检查账目/体重并读todo；不嵌套公开load。异步读期间维护申请时拒绝产物，释放准入后清理可继续。 | **PASS**：DATA-C01–03实跑，坏金额/坏日期各两拒后修同id第三次新读成功，前写→导出→后写顺序与维护竞争无死锁。原生同settings page5352两支各主读3、复制1、业务写0。只有12键且todo.updatedAt保留。跨主库/todo两键原子快照不在契约承诺内。
| 导出隐私；todo F07、expiry F05/F07、IF01/04 | `core.js:310`明确11键再组合todo；不读AI键/撤销日志，不导出deviceId。todo独立导出仍在隐私成功回调后buildExport；失败json:null阻止复制。 | **PASS（当前本地边界）**：源代码、DATA-C01以及原生实际clipboard JSON均核12键，密钥/设备状态/撤销日志未夹入；读取失败不业务覆写。没有重新获取私密原库快照，未输出其内容。实际系统剪贴板授权/写入仍NOT-RUN，见AD011。
| ledger002/003、weight005；ledger F01-AC09异常、weight F01-AC14、A29 | `ledger.js:319/348`及`weight.js:251`只赋读取资格，不回写坏数组；模块可计算安全整数数字字符串，摘要/完整导出保严格原number规则。坏日期不计入月份，保同id编辑。 | **PASS（数据保全边界）**：TF01–05/07–08/12实跑，多消费者错误态及新读恢复；未知日期编辑失败→无关写→cold原坏条/旁条保全。ledger/add:797与weight/add:569出队按id合并最新元字段；目标消失不重建或假成功。没有将金额账簿误作支付/真实资金结算链。
| ledger001、weight002/003/004；来源、保存、防重/输入AC | 新导航/按钮不新增存储或网络权限。weight备注输入限制发生在表单，保存仍走现行事务；禁用和saving守卫不替代存储准入。 | **PASS（本维影响）**：TF06/09/11/12及失败/队列覆盖实跑；实际原生保存hold/第二tap/同id/cold由qa-fields原件绑定。本席未重做GUI、全视觉或正确性全部AC签认；没有发现导航/输入修改引入数据泄露/旁记录覆盖。
| expiry004；expiry F05-AC04/DoD57；IF契约§5、AD010/013 | `track.js:66`保read/device/事件名准入，字段白名单先行；关闭事件不访问items。settings:350先持久成功再report；开启同意在成功回调才发布到DB。 | **PASS（关闭与同意边界）**：DATA-C04实跑items getter禁止、恶意保留字段覆盖、首fail/hold0、成功唯一三字段、reportEvent抛错不阻UI；原生mixed实际关闭/第二无关写/cold false。其他事件件数字段收窄与源PRD的差异单列R-TEST15-S-001，不能用关闭通过掩盖。
| kit001/002；kit F04-AC01、F03-AC04；IF08v2、自建文件隐私 | collage逐格把整数gridIndex送入exportWorkCanvas→reserve；路径来自固定USER_DATA_PATH/cc-helper-work与内部格式，grid后缀只允许1–16。cleanPreviousRun锚定新旧自建名，不接用户路径；release需active成员，在途finally后释放。tile为本地canvas文字绘制，无HTML、命令、网络执行。 | **PASS（生命周期/输入边界）**：TI02新旧名/foreign/越界/active/幂等实跑；qa-images真实文件原件证明hold时可读，卸载→回调完成后目录空且借用源保留，cold新旧名删除/foreign保留。未新看图片，不签新的视觉结论；相册授权本体、最终系统名和异常退出真机物理删除未验。
| 鉴权、注入、配置与资金适用性 | 本批35生产无服务端、管理端、云函数、身份/对象租户鉴权、SQL/NoSQL、HTML富文本执行、支付回调、依赖/迁移键或凭据配置变更。受信任准入为本地read/maintenance/consent状态；本地schema/version不新增。工具变化为测试方法/变异锚，不新增真实网络写。 | **N/A（上述服务/支付面）**；不是断言整个项目没有平台风险。对本批路径、日志和输出未见新硬编码密钥或用户正文上报。金额安全整数检查涉及账目可信性，不涉及资金三件套实施义务。

## 3. 实际验证与原件

本席Node v22.22.3；只在受控wx内存/文件系统替身执行真实业务模块，不读取微信当前库，不连接GUI，不外发遥测。

1. 11:53:26 +08运行 `node --test miniprogram/tests/review-test15-data.test.js miniprogram/tests/review-test15-fields.test.js miniprogram/tests/review-test15-images.test.js`：**42/42 PASS，exit0，fail/cancel/skip/todo均0**。命令/时点 `R/test15-round-1-security-target.json`，完整输出 `R/test15-round-1-security-target.tap`。其中已有测试的WXML/页面方法、异步IO屏障、第二写/cold与文件名断言作为相应断言证据，不宣称真实平台运行。
2. 已逐值读 `E/qa-data-g2-{scan,finals}-{failed,second-write,cold-read}.json`；两组items exact，未由一次reload掩盖第二写污染。已从 `qa-data-c-{amountFen,date}-{before,third-success}-boundary.json` 增量段独立计数新读、剪贴板产物键和业务写；从toggle before/success边界核唯一关闭事件三字段。脱敏结果 `R/test15-round-1-security-raw-evidence.json`；这是离线核读既有执行，不是本席重新点击。
3. 图片生命周期实际原件：`E/qa-images-grid-held-readable.json`（在途自建文件1001字节可读）、`qa-images-grid-unloaded-release.json`（pending0、files空、3借用源仍存在）、`qa-images-cold-cleanup-result.json`（新名/旧名删，foreign保留）。签认范围限QA实测SDK3.18.0，非真机相册。
4. QA原库恢复原件：`qa-data-end-restoration.json`、`qa-fields-release.json`、`qa-images-checkpoint2-release.json`均有逐键exact/钩子解除/maintenance null/无在途事实；原analytics=true库采用受控reportEvent+readOnly reload和新读恢复，**未cold启动原库**。合成analytics=false的cold链单独成立。私密原始快照未复制到本报告附件。
5. 已核三份 `qa-{data,fields,images}-record.md`、相关migration和显式原件。保留DATA方法时点修正、FIELDS方法失败和IMAGES两次方法失败；未将图片原生脚本末尾失败改成exit0。本席没有目视QA视觉原图，因此只引用QA视觉范围说明，不另签视觉PASS。
6. 工程事实采用 `qa-gates-record.md`、`qa-gates-repair-{record,checkpoint1,checkpoint2}.md`、impact/results-summary和准确工具diff：原4PASS/2FAIL保留，最终六工程结果为4当前执行+2有据沿用；实际mutation仅5/661、5抓到，661全实际NOT-RUN。未重复全门禁，也未以其总数代替本维判断。测试方法有效性的最终专业签认归testing。

## 4. 问题清单

### R-TEST15-S-001 — 🟡 跨维契约提示：普通事件丢失PRD统一件数字段

- **基线**：本报告35生产及当前契约基线；精确新增条件位于 `miniprogram/utils/track.js:83`。共享事件表 `miniprogram/utils/core.js:992` 只有home_view显式列item_count，`core.js:1014` threshold_change只列from/to。
- **依据冲突**：`docs/requirements/expiry/prd.md:1393`要求每个事件统一附带session_id/device_id/item_count，:1395唯一例外analytics_toggle；`docs/development/project/tasks/T-review-001-test15-contract.md:104`写“只有该事件允许件数且未omit时才计算”，与上述默认公共字段结合后需要明确解释。契约§5没有明确宣布删除其他事件公共字段。
- **可达路径与复现**：设置模板 `miniprogram/pages/settings/index.wxml:56` → `onTapThreshold`（`index.js:419`起）→主写成功后 `index.js:430` 的threshold_change→track。健康analytics=true、1件非demo物品、阈值7；执行真实页面handler改15，异步受控wx成功落盘，新读阈值15，实际report payload仅device_id/from/session_id/to，**没有item_count**。home_view正控含1；关闭事件正控三字段且无item_count，证明不是全局统计被关或桩未命中。
- **证据**：可重复脚本 `R/test15-round-1-security-count-probe.cjs`，运行 `node docs/development/project/reviews/DEV-review-20261117-01/test15-round-1-security-count-probe.cjs`；exit0表示准确复现差异，输出 `R/test15-round-1-security-count-probe.json` 为REPRODUCED。早先直接track观察另存count-observation.json；可达性结论以页面handler脚本为准。脚本使用真实页面/持久化准入/track，外部IO异步替身，无真实外发。
- **影响/安全判断**：当前是字段少发，未见额外个人信息泄露、同意绕过或数据破坏，因此S不定安全阻塞；会影响普通事件的源规则符合性及依赖该字段的统计。此🟡仅表达安全维度判断，不能替正确性/契约维度和评审官预判整体阻塞级别。
- **建议方向**：由正确性/契约维度核定公共字段与逐事件表的关系；若按源PRD保留公共件数，统一有效字段集并继续保证关闭事件完全不访问items；若要改变事件协议，需有独立需求依据并同步契约与验证。不要为补普通字段而撤回本批关闭白名单保护。

新增安全🔴0项；除该跨维提示外无新增R-ID。现有Q-TR-001/S1/OBS及平台未验在§6保留，不重编号或无依据扩大本批。

## 5. 已知旧项技术复核（独立发现完成后）

输入仅为指定 `tasks/T-review-001-test15-known-security.md` 本维摘录及对应代码/QA事实，不读原全修改单或他审。11:55:37 +08运行 `node --test miniprogram/tests/review-cr1-session.test.js miniprogram/tests/review-cr3-state.test.js`，**35/35 PASS，exit0，fail/cancel/skip/todo均0**；原件 `R/test15-round-1-security-known.tap/.json`。35含相关影响用例，不等于35条安全问题。

| 旧项 | 当前修复基线影响及技术结论 | 限定证据/不扩大部分 |
|---|---|---|
| AD010（含旧R-SEC-06） | **PASS，维持原关闭边界**。本批track/队列变化没有改变清理前持久同意快照与准入排空：先受理关闭再清空不报；已持久同意清理成功恰1，合法新增与零件正控可观测；未知/取消/失败/恢复不报。 | CR1 AD010四分支、CR3 AD010 disable/add items/zero/unknown四分支当前实际运行；DATA-C04新增mixed关闭。只证明本地统计API边界，不证明远端收件。R-TEST15-S-001是普通事件公共件数交界，不伪称其已由AD010解决。 |
| AD011 | **PASS，维持独立todo复制入口的原关闭边界**。出口仍只在授权success后构造/复制，缺失/throw/deny无复制且有分享入口；新坏源资格进一步拒不完整产物。 | CR1 AD011 missing/throw/deny/agree四分支及模板绑定当前运行；DATA两导出拒绝/恢复实跑及原生受控clipboard事实。真机系统授权/真实剪贴板写入仍NOT-RUN；不把独立todo旧项扩成App设置所有异常UI已验。 |
| AD012 / R-SEC-04 | **PASS，维持原关闭边界**。shared work-files新grid后缀兼容旧json名；能力缺失零写，在途保留，success/cancel/failure/restart清自建且保borrowed/已分享副本。 | CR1 AD012五分支当前运行；TI02及本批真实图片文件原件补新命名面。原合成分享文件系统签认边界保留；真机异常退出后的物理清除、旧版归属不明文件仍不在范围。 |
| AD013 / R-SEC-05 | **PASS，维持原关闭边界**。grantAnalytics仍在主写成功才发布；同一ledger普通事件开启hold0、失败0、成功1；再关闭后零普通事件。 | CR1 AD013当前实际执行和DATA-C04。修前在途普通外发原本NOT-RUN仍保留，不能由修后正负控倒推历史泄露。 |
| AD016/017 | **BLOCKED（沿历史必需真实证据边界，未由TEST15关闭）**。本批只证明字段辅助返回/受控相册与本地文件部分；未取得旧项真实AI、系统相册/授权等剩余证据。 | 没有重跑无影响旧GUI、没有扩大成全真实AI新要求。仅保持父简报/QA明确原边界，不新增“已通过”或关闭依据。 |

上述技术PASS交评审官核闭环，不能代其关闭；旧CR/ARCHITECT已用次数不重置。

## 6. 未验证边界、适用平台与资源释放

- expiry OF01/02、WT-P03：本次IO失败、在飞写、拒写/回滚、第二写与合成cold有证据；真机配额/永久介质故障/多设备未验。旧恢复日志协议无变更，没有将本批无schema迁移解释为可丢失D-221原件；有未完成日志时不得回退到不识别日志的旧代码。
- KIT-P02/P08：实际入口/受控拒绝/本地文件生命周期已核；真实系统选图、相册权限与设置返回、实际相册落地及后台隐私声明NOT-RUN。KIT-P03真机大图/内存时序、KIT-P06其他设备/SDK及其他工具族未验。源码没有新增网络图像上报面。
- WT-P01/02、TP-02/03、LP-01/02/03：识别协议和后端未变，受控候选回填不代表真实录音、AI、HTTPS或后台隐私配置已验。AD016/017不升级。
- Q-TR-001 items非数组终态冲突不在本批修改中；本报告坏源保全结论仅对已核的数组内损坏及契约规定读取状态成立。S1/OBS另队列保持，不凭本次安全无阻塞抹掉。
- 本席未新取截图/读原图，视觉与全AC完成度由对应QA/C/T结论承接。本报告没有以静态核对代签真实授权、平台回调、真机表现或后台接收。
- 所有本席Node/核验命令均前台完成，退出码已记录；没有启动后台服务，没有在途存储写或未知副作用。GUI/CLI/SDK从未占用，释放项N/A；未结束IDE/9420或他人进程。结束后仅交报告与证据，停止写入。
