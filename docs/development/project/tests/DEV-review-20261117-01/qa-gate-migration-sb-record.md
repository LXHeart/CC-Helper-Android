# DEV-review-20261117-01 验证执行 PROJECT-GATES-02-S9b

日期/执行人：2026-11-17，QA「测得全」。阶段：旧形状守卫迁移为真实生产调用的 Node 行为验证。fix_attempt_id：PROJECT-GATES-02-S9，切片 S9b；沿 S9a 同一任务。独立 testing 审查/裁决尚未执行。

**原五项检查 5 FAIL → 最终 5 PASS；最终有效负控 28/28 被目标原检查拒绝；F18 + S9a + S9b 的 28 项定向影响检查 PASS。整 minicheck、最终六门槛、数字同步、13 个变异锚与原生 UX QA 本段未执行。**

授权：`dispatch-qa-project-migration.md` 段2及 S9恢复细化，主理人消费 S9a 后实际续派五行为项。唯一源码修改 `tools/minicheck.js`，其余写 `qa-gate-migration-sb-*` 证据。生产、正式测试、数字文档、变异锚、HEAD/index 未改。N=2，未委派，无 GUI/服务操作。

## 基线与环境

- 输入 minicheck：`9c925f28044e5fac35916908f2c7f7681399f2051fc4f98937fcd377e06d9b8c`。输出：`2987ca6e2f03040e664e48139a11e519820156230a6272d7aeea2f32d502ac08`。run2 以后源码未改。
- 436 可执行输入沿 S9a，聚合 `a3956a9cd43245a6c64fab0aab4bad24d987b97e5ec96ac9282890dc87c1077b`；输出 `executable-baseline.json` 聚合 `090927dfff9004055113e8d9230955e1de3c6f0420fc700213097989a1d2874a`，仅 minicheck 变化。
- 441 扩展输入/输出沿 S9a，包含执行文件及 architecture、data-model、UX、派发、expiry PRD；输出聚合 `b80b7357eb87892ebb900a4a802ac76a1d3c673bbb2bff4e7769f229d3d062eb`，其他 440 文件与输入一致。生产36沿 `mini-ux-source-baseline.json`（`0abc14af…`），当前仍一致。S9a 已冻结的90份证据未覆盖。
- Node v22.22.3 / npm10.9.8，macOS 本地。通过真实 `App` / `Page` 注册对象及生产 `storage`、`storage-runtime`、`todo-store`、`core`、`track` 等模块执行；Page 宿主/setData 与 wx 存储、toast、modal、reportEvent 边界由合成夹具替代。外部存储在各 Node 子进程内存中，没有模拟器或用户设备数据变化。
- 新 `miniStorageScenario()` 有限夹具复用现有 `_page-helpers.js`，不改该文件；保存/恢复 global 描述符和全部 miniprogram require cache；不桩 `canWrite`、读取状态、清空结果或失效函数。只读资格由真实 `app.onLaunch`→`storage.load` 建立。App/ledger 意外拒绝控制分别临时替换 `storage.load` / `app.reloadData` 的返回 Promise，且在 finally 恢复，不能把该控制描述为真实 wx 故障；普通 IO_ERROR 使用真实外部 getStorage fail + 主键仍存在的枚举结果。

## 改动覆盖与预期迁移

以下文件简称均带前缀 `qa-gate-migration-sb-`。完整检查名、原分类序号、原/新日志行及对应控制在 `results.json`。旧检查名称与源码顺序保留；五项变为 await async check，使用既有 F18 async runner。增量 `incremental.patch` 为 S9a→S9b，263 行增加 /30 行删除。其他183个完整检查体逐字一致，含 F18 18项和 S9a 5项；`preservation.json` 保留逐项哈希和静态 assert 调用点数（不冒充执行断言次数）。

| AC/契约 / TC | 原形状 → 新行为判据及独立依据 | 最终实际验证 / 控制 |
|---|---|---|
| expiry §14.4 ① quiet、DoD60 / TC-S9B-01；原序号1 | 保留 fail 分支必须 warn、`!quiet` 静态要求；原简单 `save(db,true)` 文本调用正则改为真实生产新设备启动 quiet 写调用。 | 正常 quiet 保存成功；实际主键写 fail 返回 false、安全 warn、不 toast、原存储不变；非quiet失败仍提示。新设备 `app.onLaunch` 第三实参调用真实写失败，安全告警且不toast。5负控：删warn、仅非quiet warn、quiet toast、异常正文泄漏、删除生产quiet调用。 |
| DoD98 / expiry §7.3、§12；IF01/03、data-model v2 §2.5 / TC-S9B-02；原序号11 | 整文件禁止 aiKey 与 clearAll 直接含KEY_STORAGE均是旧形状；D-221合法撤销日志明确必须含独立密钥槽。改验真实load白名单、出口与五槽清空/恢复，原 core.exportPayload 污染DB控制、track字段静态限制、mask末4位/非sk脏值不出请求保留。 | 原始主库附加aiKey/aikey/apiKey被真实load丢弃；真实12键组合备份无密钥/日志/损坏副本；真实reportEvent至少1条且丢弃密钥字段。密钥槽删除失败与密钥已删后corrupted槽失败均完全恢复五原值、密钥可读及写资格；成功删除五槽、最后删日志，旧key不回现。6负控覆盖DB、core导出、12键备份内容、埋点、漏密钥槽、密钥不恢复。 |
| UX-A29、IF05、architecture §3.1/3.3 / TC-S9B-03；原序号24 | 原 `ready=storage.load().then().catch()` 源码形状改验实际 `onLaunch` / `reloadData` / ready。规格要求真实读取、并发合并及错误态，不限定表达式位置。 | 启动真实读；暂停主键read时两次并发请求共享同一Promise且仅1次主键读；释放后发布新阈值15；完成后新调用再读。已有主键IO失败兑现ioError/不可写/loadError，原数据不改；另注入loader拒绝，ready兑现错误；恢复后真实新读成功；所有readOnly路径零写。6负控：不读、复用已完成ready、无并发合并、吞IO标志、移除catch、catch谎报可写空库。 |
| ledger F-01-AC-09、IF05 / TC-S9B-04；原序号27 | 保留 dbBroken 真实函数和globalData.corrupted判据；页面必须直接调用storage.load的旧正则改验 `page.onRetry`→app公共reload→实际read。 | 损坏库首次进入为错误非空态；同一页面反复“有效库恢复→corrupted/badVersion/ioError/ioError”，每次重试新读并更新真实账目/错误态，原始库不改，成功及失败每轮零写；另注入app拒绝验证页面catch。5负控：旧ready、重试写入、错误伪装空态、broken恒false、移除retry catch。 |
| F-07-AC-10/14、expiry F-05-AC-11/12、F-07-AC-13/14、IF03/07、D-221 / TC-S9B-05；原序号30 | 保留“页面模块不得有DRAFTS、todo-store必须持有DRAFTS/clearDrafts”；设置页必须直接clearDrafts改验公共clear成功提交后的效果。架构§3.4明确失败/取消全保留，仅成功失效。 | 四个真实页面输入草稿、栈外todo草稿和待回填均已建立。打开modal/取消不写不失效；实际部分删除失败完整回滚，保持同对象草稿/栈外对象身份。暂停最后日志remove：五槽已删但日志仍在，草稿及成功提示保持原态；放行提交后同页面草稿/回填清除，ready可写空库，onShow不复活。再以仅settings在栈的真实确认清空证明中央栈外清理。6负控：确认前、忽略取消、入口提前失效、提交前失效、成功不失效、漏栈外清理。 |

新夹具改变临时globals/cache，因此有据选取 F18+S9a+S9b 共28个原检查验证隔离；run2真实28 PASS，排除160，不重跑整个npm或minicheck。原F18/S9a断言不改；同组PASS不能代替其余未跑检查。

## 方法自查、原红与有效控制

1. **S9B-METHOD-01**：首次 `current-five` 为4 PASS/1 FAIL，夹具使用threshold14，违反expiry PRD §7.1闭集3/7/15/30；生产正确归一默认7。换合法15，保留首轮源码 `run1-minicheck.js` 与输出，不计生产失败。`current-five-final` 初次转5绿；后续补边界后以run2为最终原检查结果。
2. **S9B-METHOD-02**：controls-run1中28负控有1存活：`clear-success-no-offstack`。已挂载todo页的自身invalidator也会清草稿，掩盖中央清理缺失。保留存活PASS、变体和模块加载证据；只在第五原检查追加8行“仅settings在栈”场景。run2重跑五项、六个清空控制和28项隔离；全部符合预期。run1→final仅此8行新增，移除该块可使整个源码与run1逐字相同，证明其余有效控制和helpers可沿用。
3. **S9B-METHOD-03**：专业收尾发现原 `app-catch-removed` / `ledger-retry-catch-removed` 把catch换为then，分别在seed/正常重试提前FAIL，**不能证明拒绝分支被守住**。原备份密钥泄漏添加第13键先撞形状，不能单独证明内容断言。保留旧cases/runner/日志，修正三个既有case（不新增case、无门禁源码变更）：移除完整catch块；把合成密钥写入现有threshold字段保持12键。run3仅运行三项，分别准确在app拒绝、页面拒绝、备份内容泄漏断言FAIL。

最终 `controls-final.json` 采信19个源码/方法未变的run1控制、6个run2清空控制、3个run3纠正控制；**28个专业有效负控，无未结存活项**。run1机械matching计数及原输出不覆盖，不能脱离上述方法判读直接称28有效。三份 `method-error*.json` 区分测试方法问题与生产问题；本段未发现需开发修复的新生产缺陷，计数由主理人按同一S9作者自查结算。

## 执行方式与原始证据

命令：`node docs/development/project/tests/DEV-review-20261117-01/qa-gate-migration-sb-selected.cjs <case-id>`。runner只在内存编译完整minicheck副本并按完整原名称选择，每次验证执行+排除=188；正式minicheck没有selector。变体精确文本替换必须命中1次，`fs.readFileSync`和 `.js` Module加载钩子仅作用于子进程内存，不写生产文件；日志 `S9B MUTATED MODULE LOADS` 证明运行分支实际加载变体。仅 `quiet-warning-removed` 由前置静态warn断言捕获、未需加载变体，单独按静态负控记。

最终五项：2026-11-17 15:54:59.596443–15:54:59.870158 +08:00，`run2-current-five-verified`，5 PASS、exit0、excluded183。最终影响：15:55:00.288569–15:55:01.273070 +08:00，`run2-impact-f18-s9a-s9b`，28 PASS、exit0、excluded160。原五红、首轮方法错误、全部控制和run3精确起止/真实exit在各自JSON；对应stdout/stderr完整保留。

28有效负控均有目标原检查的一条FAIL及有限选择结束标记、exit1，不用超时/语法异常冒充捕获。修正后的app去catch还使生产内部pending.then观察者出现二次未处理拒绝；runner**仅该case**记录为 `S9B EXPECTED SECONDARY UNHANDLED S9b unexpected loader rejection`，检查本身已明确捕获错误ready并FAIL，不以该附带错误替代断言。正常运行及删除失败控制的 `storageRemoveFailed ..._aikey/_corrupted` 是合成删除故障产生的安全日志，仅含键名、无密钥值，保留stderr原文，未冒称stderr全空。

16:17服务429在run2与部分专业核证完成后发生。主理人 `root-s9b-interruption.json` / 436执行和139证据manifest为机械保全；恢复先逐文件verify一致，再继续专业收尾和上述必要run3，不重新执行已完备有效组。该root材料不代表QA完成或独立审查通过。

## 限制、缺陷台账和剩余门槛

本段为Node真实生产模块+替身宿主执行，未运行微信原生点击、原生弹窗、系统权限、网络/埋点后台或真机；手动调用modal.success是明确的外部回调控制，不是用户真实交互。存储fail/getStorageInfo为合成wx边界，不证明特定设备底层行为。两类删除失败验证的是同会话真实回滚，未补跑进程崩溃/冷启动恢复矩阵；此边界不抹去此前A2专门证据，也不把历史测试冒充本次执行。

既有分类中五项测试旧形状已在本范围修复并重跑；生产BUG-review-017/018仍需独立UX QA，不由本段关闭。数字同步、13锚局部验证、最终串行 npm→selfcheck→DoD→minicheck→precheck→optimize，以及独立审查/裁决为NOT-RUN。本段静态/行为守卫完成不构成开发整体或最终门禁PASS。

## 冻结和交接

`evidence-index.md`集中列出正式record/results、最终控制采信、原错误/存活证据、原新源码、增量diff、保留证明、441输入/输出、436执行和证据manifest。`release.json`核HEAD/index未变、无在途门禁、无GUI、无启动/停止服务；业务数据只在已结束子进程的合成存储中。源码停写，本段证据齐后交回主理人，待消费后安排下一段。
