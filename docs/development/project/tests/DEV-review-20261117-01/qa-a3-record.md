# DEV-review-20261117-01 · A3-01 QA 执行记录

日期/执行人：2026-11-17 Asia/Shanghai，QA测得全。任务T-review-001 A3，D220/D221/C019；fix_attempt_id **DEV-review-20261117-01-A3-01**。N=2含主理人，无后代。生产源码只读；仅正式测试和qa-a3证据改动，未改依赖、索引、Git提交或既有冻结证据。

**结论：FAIL。正式82项=80 PASS/2 FAIL；2反例归BUG-review-003回填显式意图保护缺口。本次必需AC未满足，A3不能交完成。主理人已结算本批有效开发失败1；A1历史失败1、A2有效失败0分别保留。** 已完成最小原生单位反例并安全释放GUI；按主理人收敛指令停止扩展全量门禁，交mini修复，不等完整视觉报告拖延。B可由主理人另行安排独立开发，本记录不为B或全项目完成背书。

## 输入、版本、环境与预期

- 源输入：mini-a3-receipt.md / mini-a3-incremental.diff；30文件 aggregate `5c5ca167ca7fc1af553c379c6641c0c030f26861101d0612ca8f4fcba5b9f242`，QA进入及退出均完整verify。HEAD 9000bd6402f5e5ab037e79ccf58f4644b5e257bd不是未提交源码替代标识。
- 预期：weight F02 AC03/04/11/22/23及来源表第74–82行；F03 B9第86行、显式意图第99–102行、AC19；project A17/A29；architecture §3.5/3.6、IF01/05/07。不是按当前实现或作者输出确定期望。
- 独立关键原文：F02:82“显式选择日期/单位/清备注受保护”；F03:99“数值+单位作为一组保护；手选日期/清空备注等显式意图保护”。单位冲突时**至少不能覆盖用户明确单位**。需求没有在这句明确选择“整个组不填”或“转换至用户所选单位”；本测试只断言单位不变，不擅加换算方案。如开发需在二者择一，请主理人转架构做窄裁定。
- Node v22.22.3；真实App→production storage reader→Page生命周期→存储/冷读，替身仅wx外部IO、导航、系统modal响应。新before-ready用例确实阻塞主键get，回填先到再释放，完成真实ready微任务；不是同步thenable伪装生命周期。
- IDE为既有用户登录本地项目miniprogram；官方wechatide -c Codex skill0.3.11/实际SDK3.18.0，currentPage/query/input/tap/evaluate/screenshot。GUI独占来自主理人明确移交及mini收尾回执。模拟器合成IO不是物理介质/真机/真实识别服务。
- 测试输入快照51文件；本段仅修改t-weight-001-pages并新增review-a3-lifecycle、review-a3-overview。测试终态53文件见qa-a3-test-baseline.json，源码verify/补充依赖哈希见qa-a3-source-after.json。

## AC / TC / 证据回链

| AC / 风险 | TC | 实际执行与断言 | 原始证据 | 结果与边界 |
|---|---|---|---|---|
| F02 AC03/04，F03 AC19/B9，§3.5 | TC-review-003 | jin偏好、双时序67.5kg回填，完整onShow+ready后保存；真实新runtime冷读67500g。手填135斤/昨天/备注经实际偏好新读、密钥更新和语音返回仍保留 | lifecycle-first.log前4项 | PASS，Node业务链；不等于真实识别 |
| F02显式清备注/F03 B9 | TC003-note | 真实Page input135、note填后清空；handoff语音note→onShow+ready；预期空，实际识别note | lifecycle-first.log第5项；review-a3-lifecycle.test.js | FAIL；原生空字符串输入被CLI参数限制，原生BLOCKED |
| F02显式unit/F03 B9 | TC003-unit | 空值明确选lb→已确认67.5kg返回；预期lb受保护，实际kg。Node与模拟器真实确认回填同现象 | lifecycle-first.log第6项；native.log；unit-before/after两图 | FAIL；原生确认路径成立，候选由合成finishSettle准备 |
| F02 AC11及失败恢复 | TC003-unit-confirm | 真Page unit挑选→外部modal取消后135jin；确认135kg；实际主键set失败保输入且零导航，再合法保存冷读单条135000g | lifecycle-first.log第7项 | PASS Node；系统modal真实点击BLOCKED未补 |
| F02 AC22/23，A17 | TC-review-007 | overview/home/list/stats/edit逐来源：单位子层先关、取消零写原状态；重新进入无取消草稿；保存按来源/记录通知；编辑保id/source/rawText/createdAt，edited=true；新增再清编辑状态 | lifecycle-first.log第8–13项 | PASS Node；不是系统导航/手势/实际焦点证明 |
| A29 / §3.6 / IF01/05 | TC-review-008 | 32坏样本：金额/克/必要id/type/date/time/unit及非数组集合；每例真实reader→卡隔离→导出json:null→raw字节不变/零写→同页onRetry实际新读取恢复 | qa-a3-independent.log，review-a3-overview.test.js | PASS 32；非数组占位额外拒绝整库写 |
| A29/合法旧数据 | TC008-positive | 合法空、整数、上下界、旧schema缺后加集合共5正控制，正常汇总/导出，读不回写 | independent.log | PASS 5 |
| A29/IO_ERROR恢复 | TC008-read-error | 已存在主键IO失败是真整页错误/禁导出，解除后真实新read恢复123.45/67.5，零写 | independent.log | PASS 1 |
| 既有体重受影响用例 | legacy31 | 原红3项保留，迁移取消错误预期与2个写准入夹具；原31项最终全过 | legacy-before.log、qa-a3-before/；independent.log | PASS31，迁移需审C独立复核 |
| 反例敏感性 | M003/M008 | 临时隔离副本移除草稿单位保护/ledger聚合字段校验，各基线exit0、变异exit1 | sensitivity.cjs/log和4份base/mutant.log | PASS2变异；不重复计入82项 |
| mp-weight-add视觉 | TC003-unit | 两张当前实际截图由QA逐张view_image，磅→公斤差异与新读一致 | qa-a3-visual.md | 业务FAIL；同状态原型配对NOT-RUN |

32坏样本+5正控制+1IO=TC00838；生命周期13=11PASS/2FAIL；旧31PASS，合计82=80PASS/2FAIL。重复敏感性和原生事件不累加自动通过数。没有跳过失败断言、标todo或弱化原预期。

## 实际改动覆盖及测试迁移

| A3生产变化 | 当前覆盖 | 未闭合部分 |
|---|---|---|
| weight/add.js unitTouched、reloadUnit、onShow、onCancel/invalidate | TC003/007实际Page生命周期、外部IO、冷读及2条新红例；真实原生unit回填 | 显式note/unit保护失败；系统返回/实际焦点未验 |
| weight/add.wxml page-container | 读取实际绑定；新选择单位与取消入口实际操作；作者API返回记录只作历史线索 | 系统导航栏/右滑/物理返回、日期picker取消BLOCKED；API navigateBack不作等价完成 |
| ledger/weight纯字段验证 | 32矩阵及5正控制实际reader→聚合，M008反向敏感性 | 独立纯函数全量/全部L1门禁未重跑，故障交修后按影响面续跑 |
| overview卡校验/moduleErrors | 每坏例其余卡准确、当前卡空指标error；恢复真新read | QA本段未独立操作原生卡级错误画面；作者图不冒充QA复核 |
| storage组合导出校验 | 坏数组/坏集合json:null，无raw覆盖；合法数据导出成功 | 全组合导出既有全量套件未重跑，本批未做全门禁 |

迁移的独立依据：
1. t-weight取消旧要求“总览来源redirectTo体重首页”实际红；F02:76、AC22及A17要求取消回发起总览位置，只有保存回体重首页。因此改navigateBack并保留零记录断言。
2. 保存/清目标旧夹具只core.setDB，本轮IF05读取准入未成立；补正式loadStoredDB读外部raw，业务重量67500/目标清空等断言完全保留。作者A2输入回放也有这两红，但QA判断依据为IF05真实准入，不单采作者说法。
3. 原文件qa-a3-before/t-weight-001-pages.test.js与31=28PASS/3FAIL原输出均冻结；修改后69组内31全过。新文件node --check、旧文件git diff --check均exit0。测试方法/预期迁移交审C复核，QA不自称审C认可。

## 缺陷台账与计数

| BUG / 子例 | 最小复现 / 预期实际 | 责任 / 当前状态 |
|---|---|---|
| BUG-review-003 / A3-note | input135斤→note='will clear'→note=''→语音含note→onShow；预期note=''，实际识别文本。代码applyPendingVoice只判断trim为空，没有主动清备注意图 | mini；A3-01 FAIL，未修复。Node运行日志第5项 |
| BUG-review-003 / A3-unit | 空值→显式选择lb→语音67.5kg确认；预期单位lb不被覆盖，实际kg；applyPendingVoice未检查unitTouched | mini；A3-01 FAIL，Node第6项+原生确认路径均复现 |
| CLI empty input限制 | input --value ''返回MCP -32602 value min1；CLI外壳exit0不代表动作成功 | 环境/方法BLOCKED，非产品失败。解除需官方允许清空/可靠原生键盘通道；不重复已知CUA失败 |

两红例属当前交验实现失败，不断言是相对A2新引入回归。主理人确认一次A3-01有效失败结算（同批同根因2例），不是A3连续失败2次；integration新增0。源码交mini，下次修复需新基线及同反例→影响面，旧失败保留。

## 原生现场、工具边界及安全交接

- 执行日志从首次runtime currentPage到末次console均追加qa-a3-native.log，最后已冻结。运行开始总览、无probe/loadError/reloadPending。8个wxIO用合成map隔离，真实6键原值/存在位仅内存保留，拒绝真实journal存在的场景。synthetic key仅解锁语音入口，没有发ASR/录音/网络请求。
- 真实总览快捷→135斤输入→备注输入成功；空字符串清空因官方CLI参数schema拒绝，读取证实备注未清，没有把未触达原生动作判业务失败。返回/取消后再次真实总览快捷新建，真实unit-pick→lb，读得valueDraft=''、unitTouched=true、sets0。
- 真实.voice-btn→语音页，finishSettle仅配置合成识别候选；真正查询并tap核对主按钮。返回add后新读67.5kg、unitTouched=true、sets0、records0，两个截图已实际看过。未用setData/callMethod替代确认动作；明确finishSettle不是ASR链验证。
- 收尾真实取消回总览，逐引用恢复8IO，真实6键逐项内存比较全相等；真实写/删转发0，pending0，probe删除，生产readOnly reload state ok/writable true。末页overview、loadError/reloadPending false，console error过滤空。无在途写/系统modal/新后台服务/pendingTask；IDE保留。GUI已由消息明确释放主理人，此后不再操作。
- page-container官方文档作者摘录说明HarmonyOS暂不拦截返回，项目当前PRD/config未检出明确HarmonyOS支持承诺；现有风险/令牌提及iOS/Android。此处仅保留**平台适用未确认/NOT-RUN**，不将Harmony特例直接判当前产品缺陷，不当N/A注销。官方API返回拦截历史证据不证明系统导航/手势/硬键。

## 剩余范围与冻结

必需未过：上述2条产品FAIL。还未闭合：原生清空note、系统单位确认取消/日期picker取消/系统返回与焦点、完整同状态原型配对、QA总览原生错误卡复核、真机/物理介质/真实识别链。属于先前边界和本批收到FAIL后有序收敛，不宣称A3全通过。B和终局全门禁本段NOT-RUN，另派。

为使修复立刻可用，本段完整证据均已写完：qa-a3-evidence-index.json索引包含本段记录、原红/新结果/变异/测试快照/2截图/GUI恢复和前后基线。正式测试当前两红保留。自此停止本席文件写入及GUI操作；下一责任主理人转mini修复，并交原维度审查。开发最终交付后的项目独立验收仍由用户发起，本席没有提前启动③。
