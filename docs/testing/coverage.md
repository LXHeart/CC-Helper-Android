# 覆盖矩阵：TEST-review-20261119-01（唯一当前稿）


## v1.9 TEST15终核执行事实（2026-11-21）

以下为四段最终交接消费后的当前事实，逐断言主去向仍以本文件 141 行明细为准。

- **本轮参数包**：89 个唯一包，74 PASS/4 FAIL/11 BLOCKED/0 NOT-RUN；段1 20P/1F，段2 20P/6B/2F，段3 22P/5B/1F，段4 12P。
- **唯一 TC**：30 个选中 TC 聚合为 16 PASS/3 FAIL/11 BLOCKED；FAIL=003、024、047，BLOCKED=012、013、014、015、018、019、021、026、028、031、048。参数包成员 PASS 不得抬升含 BLOCKED/FAIL 贡献的整 TC。
- **视觉**：业务判据 48 条=43 PASS/5 FAIL；另 1 条通道自检 FAIL 排除在业务分母外。视觉仅核可见判据，不替代持久化、原生系统边界或整 TC 门槛。
- **I-024**：I-024-01/02/03 三项 PASS，作为额外公共字段影响检查，不并入 141 条主断言。
- **源义务**：95 编号 AC + 1 条真实 PRD 条款=96 源验收项；141 条断言（139 适用/2 工程 N/A）。当前 4 项源义务不满足（project A21、expiry F05AC04、expiry F06AC04、PRD-6.5 写盘失败），89 项待验证，1 项满足（weight F-01-AC-14），2 项工程 N/A。E09 三消费者失败证据见 [segment3 results](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/rounds/regress-test15/results-mini-segment3-20261120.md) 与 [visual3-01 index](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/rounds/regress-test15/visual-judge-segment3-01-index.json)。
- **013-T02**：同页 overlap 补证 PASS 只证明同页队列；dual-a2 的 B-commits-while-A-pending 断言失败、dual-a3 截图失败，均未形成双页业务通过。两次恢复证据分别为异常与 PASS；双真实页面断言仍 BLOCKED，不得以同页结果或旧周期通过替代。
- **②/历史**：②采信 0；H01–H07 仍为未批准历史候选，H03–H07 的共享存储代码变更影响未解除。
- **恢复/残留**：四段 K6/extra、源码/缓存差异和 GUI 控制均已核对；两枚 preview tmp 因 unlink 权限拒绝留存，已复制入证据目录。该残留不是业务 FAIL，但解除需 root/IDE 用户或平台生命周期回收后按路径复核。

本节与旧 v1.8 计划/历史段落并存；旧数字仅作历史事实，最终覆盖以本节、四段 results、视觉索引和终核交接为准。

版本 **v1.9**；2026-11-21 Asia/Shanghai；作者③设计席。v1.8内容以下仅作历史快照。原周期范围由C-020/D-222指定CR001–015、DQ001及共享依赖core影响；本次D-224指定TEST15限定回归，当前262目录快照见本轮inputs；原198修前文件快照见[inputs/source-baseline.json](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/inputs/source-baseline.json)。范围清单以下逐源列出，不使用上一周期104AC作新分母。

## v1.9限定回归当前账

本轮[逐参数选集](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-selection.md)包含全部可执行差额、未选/旧阻塞去向、原件候选审核、48TC反向表及模块去重。下方原138源行**ID/独立预期/原TC映射逐行保留**，v1.7补2个①源AC各1行至140，v1.8再补1真实PRD源条款/1行至141；原140独立预期/TC映射保持，仅更新定向失败/方法事实；完整原件见[before](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/inputs/regression-test15-20261120/before/docs/testing/coverage.md)。

- 本轮30TC（P0=8/P1=22）、**89参数包**、TC024原3额外检查。最终包分布为段1 20P/1F、段2 20P/6B/2F、段3 22P/5B/1F、段4 12P；段3 results中的15P/12B/1F是独立视觉消费前快照，最终口径已消费visual3-02/03判定，以本节及round report为准，原执行记录保留。额外3检查P。003/024/047有确定FAIL，其余整TC待全面核销，不以包数代TC。
- **141主行=97新测差额（69编号AC+1PRD源条款）+7③历史候选（4AC）+35未选保留+2工程N/A**。源验收项为95编号AC+1真实PRD条款=96项（94适用/2N/A）。当前4项不满足（project A21、expiry F05AC04、expiry F06AC04、PRD-6.5）；89项待验证；weight/F-01-AC-14满足；2项工程N/A。额外3检查不并141，失败照样阻闭环。
- 选中30/未选18互斥并集48，48原必需门槛保留；未选18=001/005/006/007/011/016/020/022/023/027/030/032/033/034/040/041/045/046。原P0/P1未选是限定范围有据，不是低风险②豁免。
- ②采信候选/批准0；③历史H01–H07共7断言/4AC/3TC、批准0；H01/H02曾因todo004暂停，本版只按已核导航依赖重提，H03–H07保持候选。原件/版本见[history-candidate-audit](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/inputs/regression-test15-20261120/history-candidate-audit.json)与[定向专业回执](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-design-followup.md)。不与97新测行重复归类。
- 需求/原型未改；architecture2.3/data-model2.1/TEST15契约1.2；**262目录文件完整快照/198生产口径35变化**。②15BUG状态由root维护，todo004为③新发现，不预断TEST15引入；旧A/C/FAIL保留。DATA/FIELDS各1有效源码失败不重置。
- 本次只消费源义务/选集/两轮定向判据和todo004/expiry004/expiry005，不执行全量逐行结果结算。下方未更新行的NOT-RUN及“v1.6执行前登记”是冻结起点，不能拿来否认段一实测，也不能据其旧PASS签新PASS。完整原件继续引用。终裁前按48TC/95编号AC+1PRD源条款/141断言完整核对。

## v1.8段2失败影响与增量（历史设计记录；最终结果见上方v1.9）

唯一新源条款 `expiry/PRD-6.5-写盘失败/a1→047` 直接指向expiry PRD第680行“全部用户可见写”与F05设置开关定义；不冒称新AC编号、不改原140条。唯一新包R15-047-E09三个必需成员notify/dnd/continuous的fail→原地一次retry→阈值第二写/cold；现NOT-RUN。原包024-T02仅补failure-visible-supp失败提示图，包/断言分母不增。完整逐成员前置/停止/清理见[段2专业回传](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-design-failure-followup.md)。

expiry004清理交错fail/success各已确认事件0，普通事件0及数据保护P保留；已有T01/T02/T04和三额外检查支持影响收口，不新增清理矩阵。expiry005共享setFlag的三个原生switch失败展示/即时retry纳E09，analytics独立处理有T02回滚正证。H01–07不含上述失败依赖，继续候选未批准；若补测揭示底层commit/阈值/旁数据问题再暂停相关候选。

013-T01/014-T02坏源A与独立C拒写/cold、修源正控足够所选包，核定PASS并保原方法BLOCKED；013-T02同页重叠P不等于原双页并发，包仍BLOCKED。018a4同会话真实列表续稿有效，不能将早取overview false判丢稿；native/图仍缺。所有普通未消费行保待终核，不外推段3/4通过。

## v1.7定向增量与证据边界（历史时点保留）

原总览保存落点对应project/F-01-A21/a1→003，todo F01第84行与project A-3第91行确定成功应进入归属列表并定位。段一timeline/added/listed证明保存后overview直到主动查看；本行FAIL，原完成/撤销/冷读正证不抵销。新增todo F01AC01/a1→003及AC15/a1→028分别映射新包003-T02（列表/空态保存）与028-T01（跨来源/空态取消），全部NOT-RUN。源为todo F01第84/85/124/138行，既存真实AC而非实现反推，分母93/138→95/140，原行不改义务。

017-T04读raw exact/零写，旁未完成B原缺doneAt仅补null且已有值/成员保全，按F07第100行及TEST15§2.1第4项为合法兼容，参数PASS但写后非字节exact。010-T02真实公开返回onShow读允许，链内无测试侧load/seed；逻辑PASS仍待图，不证明无读缓存工程断言。044-T01坏源编辑与预开列表C分别拒写/cold证据有效、包PASS；044-T02失败→C→cold及同页不重输重试分开、包PASS，日期picker仍缺。原四强BLOCKED及方法失败记录保留。源/原件逐条见[专业回执](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/regression-test15-design-followup.md)，本席未新执行业务或判图。

段一原执行账11P/1F/9B保留；按本核定14P/1F/6B，六待图包=008-E01、017-T01、017-T02、010-T01、010-T02、025-T03。全轮88包只按唯一包计，新增2包都在段2；不把原件成员数/图数当TC数。根级后续视觉新增判据另由root登记。

## 源清单与分母

原基线74AC/97断言/42TC，v1.2为90AC/132行/48TC，v1.3为91AC/134行/48TC；历史冻结稿均保留。v1.4最小增加weight F01AC14、expiry F05AC04共2源AC/4行/0TC；v1.5只消费两项补证并更正a3公共上下文文字，v1.6为 **93源AC（适用91、工程N/A2）、138断言（适用136、N/A2）、48必需TC**；v1.7有源补2AC/2行后现为**95AC（93适用/2N/A）、140行（138适用/2N/A）、48TC**。原134行ID、预期、TC去向逐行保留。TC024两项最小补证在v1.5已消费，无NOT-RUN仅属修前历史；v1.6受影响贡献现待新测，旧失败/阻塞保留。v1.8再补1真实PRD源条款/1断言为96源验收项/141行，95编号AC不变。本版不签最终验收。

| 模块 | 源文件（当前基线） | 本次全量AC-ID | 数量 |
|---|---|---|---:|
| project | [F-01-原型优化-暖纸调性与今日总览.md](../requirements/project/requirements/F-01-原型优化-暖纸调性与今日总览.md) | F-01-A1、F-01-A16、F-01-A17、F-01-A21、F-01-A25、F-01-A26、F-01-A27、F-01-A29、F-01-A30、F-01-A35 | 10 |
| expiry | [F-01-首页.md](../requirements/expiry/requirements/F-01-首页.md) | F-01-AC-03 | 1 |
| expiry | [F-04-分类.md](../requirements/expiry/requirements/F-04-分类.md) | F-04-AC-01、F-04-AC-03 | 2 |
| expiry | [F-05-设置.md](../requirements/expiry/requirements/F-05-设置.md) | F-05-AC-11、F-05-AC-12；v1.4新增F-05-AC-04 | 3 |
| expiry | [F-07-数据持久化.md](../requirements/expiry/requirements/F-07-数据持久化.md) | F-07-AC-04、F-07-AC-06、F-07-AC-10、F-07-AC-12、F-07-AC-13、F-07-AC-14 | 6 |
| ledger | [F-01-记账首页与账目列表.md](../requirements/ledger/requirements/F-01-记账首页与账目列表.md) | F-01-AC-09、F-01-AC-10 | 2 |
| ledger | [F-02-手动记一笔.md](../requirements/ledger/requirements/F-02-手动记一笔.md) | F-02-AC-10、F-02-AC-11、F-02-AC-12；新增F-02-AC-13、F-02-AC-20 | 5 |
| expiry | [prd.md §6.5第680行](../requirements/expiry/prd.md) | PRD-6.5-写盘失败（真实PRD源条款，非AC编号） | 1源条款 |
| todo | [F-03-完成与撤销.md](../requirements/todo/requirements/F-03-完成与撤销.md) | F-03-AC-01、F-03-AC-02、F-03-AC-03、F-03-AC-04、F-03-AC-05、F-03-AC-06、F-03-AC-07、F-03-AC-08、F-03-AC-10、F-03-AC-11、F-03-AC-12 | 11 |
| todo | [F-07-存储与导出.md](../requirements/todo/requirements/F-07-存储与导出.md) | F-07-AC-01、F-07-AC-03、F-07-AC-04、F-07-AC-06、F-07-AC-07、F-07-AC-10、F-07-AC-11、F-07-AC-14；新增F-07-AC-02、F-07-AC-05 | 10 |
| weight | [F-01-体重首页与快速记录.md](../requirements/weight/requirements/F-01-体重首页与快速记录.md) | v1.4新增F-01-AC-14 | 1 |
| weight | [F-02-手动记一次体重.md](../requirements/weight/requirements/F-02-手动记一次体重.md) | F-02-AC-01、F-02-AC-03、F-02-AC-04、F-02-AC-11、F-02-AC-15、F-02-AC-16、F-02-AC-17、F-02-AC-20、F-02-AC-22、F-02-AC-23；v1.3新增F-02-AC-19 | 11 |
| weight | [F-03-语音记一次体重.md](../requirements/weight/requirements/F-03-语音记一次体重.md) | F-03-AC-03、F-03-AC-19、F-03-AC-20 | 3 |
| kit | [F-02-图片处理内核.md](../requirements/kit/requirements/F-02-图片处理内核.md) | F-02-AC-01、F-02-AC-02、F-02-AC-03、F-02-AC-04、F-02-AC-05、F-02-AC-06 | 6 |
| kit | [F-03-图片工具集.md](../requirements/kit/requirements/F-03-图片工具集.md) | F-03-AC-01、F-03-AC-02、F-03-AC-03、F-03-AC-04、F-03-AC-05 | 5 |
| kit | [F-04-拼图工具集.md](../requirements/kit/requirements/F-04-拼图工具集.md) | F-04-AC-01、F-04-AC-02、F-04-AC-03、F-04-AC-04、F-04-AC-05 | 5 |
| todo | [F-01-录入.md](../requirements/todo/requirements/F-01-录入.md) | 原F-01-AC-17、F-01-AC-20；v1.7补F-01-AC-01、F-01-AC-15 | 4 |
| expiry | [F-03-详情.md](../requirements/expiry/requirements/F-03-详情.md) | 新增F-03-AC-03、F-03-AC-04、F-03-AC-05、F-03-AC-06 | 4 |
| expiry | [F-06-提醒.md](../requirements/expiry/requirements/F-06-提醒.md) | 新增F-06-AC-01、F-06-AC-04、F-06-AC-05、F-06-AC-06、F-06-AC-07 | 5 |
| weight | [F-06-记录管理.md](../requirements/weight/requirements/F-06-记录管理.md) | 新增F-06-AC-15 | 1 |

所有未列入本次清单的全项目旧AC及其历史未完成项仍保存在[上一周期归档](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/history/TEST-project-20261115-01-final-20261119/coverage.md)及原cycle；它们没有被删除或宣布已满足。原周期为开发内容全周期core验收；本次v1.7仅TEST15限定回归及有源失败影响扩测，不重开原全周期或全项目。图片族仅F02公共管线、F03受影响导出、F04，二维码/拼豆/其他算法未变更；旧L3扫码/随机源/BMI/订阅/后台隐私条款继续留历史去向，不算本周期PASS。

## 全量AC逐必需断言去向及证据映射

本表合并模板“全量去向”和“断言映射”，避免同一断言出现两份主去向。TC列为必需证据组合，涉及多TC须全部完成；test-cases各条“必需贡献”给出实际子场景，不能把复合AC全文在单TC下当作已覆盖；同TC可关联多个AC，但只计一次TC。历史v1.5消费smoke、round-1-A/B/C/D/E1/E2及TC024-final原件；v1.6现逐行更新当前主去向和适用性，不覆盖旧attempt。断言行按FAIL优先、明确阻塞次之、普通未跑再后汇总；行内PASS仅表示该断言的必需贡献已有证据，AC还须核所列必需TC全部PASS。BLOCKED/NOT-RUN不等于产品失败。

修前证据索引（以下环境、恢复、视觉统计均属v1.5历史；不声称修后重跑；下表短名相对本cycle，具体attempt见原件）：[S：smoke最终总表](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/rounds/smoke/results-mini-20261119-01.md)、[A：round-1-A最终对账](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/rounds/round-1/results-mini-a-20261119-01.md)；S-fixture目录为`fixtures/smoke-01/`，A-fixture目录为`fixtures/round-1-a/`。 [B最终结果](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/rounds/round-1/results-mini-b-20261119-01.md)及[结构化最终表](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/fixtures/round-1-b/final-summary.json)为018–025依据，B-fixture目录为`fixtures/round-1-b/`；[BV原始视觉](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/rounds/round-1/visual-judge-b-20261120-01.jsonl)6 PASS/1 FAIL，原生像素与hash provenance已由root核验。 [SV视觉raw](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/rounds/smoke/visual-judge-20261119-01.jsonl)业务8判据PASS，另2条通道自验不计业务；[AV视觉raw](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/rounds/round-1/visual-judge-a-20261119-01.jsonl)业务6 PASS/2 FAIL。视觉只核其单一可见判据，数据/行为依对应run；不把视觉行数当TC或AC数。

本轮方法为原工程IDE真实入口/元素操作、同对象存储新读及真实canvas文件测量；受控wx读写故障、平台确认/选图/剪贴板/保存出口逐行披露。实际SDK3.18.0，screen375×812/window721，官方CLI0.3.11与既有automator0.13.0/9420；未证明真机相册/真实识别。A末K6 exact、探针解除与198文件一致见[final-check](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/fixtures/round-1-a/final-check.json)，root复核见[after-a-source-index-check](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/inputs/after-a-source-index-check.json)。B末K6及额外1历史键均exact、198源码无变，探针/maintenance/reloadPending解除、无pending/unknown；见B-final-summary。历史键按原值保留，不声称全存储无历史测试键。

C索引：[C最终results](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/rounds/round-1/results-mini-c-20261119-01.md)、[C-final-summary](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/fixtures/round-1-c/final-summary.json)，C-fixture均位于`fixtures/round-1-c/`；[CV原始6判](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/rounds/round-1/visual-judge-c-20261120-01.jsonl)=4PASS/1FAIL/1inconclusive，[CV05-R1](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/rounds/round-1/visual-judge-c-20261120-02.jsonl)=PASS。R1纠正manifest中135斤为原截图实际67.5kg，复用同图判按钮可见，原inconclusive保留。CV01仅判原生确认文案，CV04仅判保存中文字；均不证明原生操作或disabled。

C结束2026-11-20 01:50:42.201+08：K6+额外1历史键exact，198源码无漂移，官方冷刷新overview单页；探针解除、maintenance/reloadPending=false、pending/unknown=0，无真实媒体/业务外发；见[C-final-check](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/fixtures/round-1-c/final-check.json)。C031采用`TC031-reconciled-checks.json`按project PRD§9.3与expiry PRD§6.1–6.2独立日期计算，21时点全匹配（20个031快照+029-a7编辑回总览）；原6处把全部未处理物品误当时间充足物品的oracle不匹配保留为测试资产更正，不算产品FAIL。

D/E索引：[D最终results](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/rounds/round-1/results-mini-d-20261119-01.md)、[E1最终results](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/rounds/round-1/results-mini-e1-20261119-01.md)、[E2最终results](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/rounds/round-1/results-mini-e2-20261119-01.md)。下表D/E1/E2短名分别指fixtures/round-1-d、round-1-e1、round-1-e2及其最终有效attempt。独立视觉原件为rounds/round-1/visual-judge-d-20261120-01～04.jsonl、visual-judge-e1-20261120-01～03.jsonl、[E2视觉](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/rounds/round-1/visual-judge-e2-20261120-01.jsonl)，各provenance由root核hash及原生通道。本席逐原JSON判据消费，未把执行自检当独立视觉。

有效视觉67判据=59PASS/8FAIL，其中62必需（56P/6F）、5辅助（3P/2F）；通道自验不计，CV05原inconclusive保留而R1替代其当前状态，不重复分母。D17=16P/1F（1辅助），E1 17=15P/2F（3辅助、14必需全P），E2 4=3P/1F（1辅助）。辅助NaN污染FAIL不升格规范AC；DV15的PASS仅证缺入口画面事实。E2最终2026-11-20 05:08:49.920+08 K6/extra精确恢复，198源码与暂存不变、probe解除、pending/unknown为空；[final-check](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/fixtures/round-1-e2/final-check.json)与[root文件复核](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/inputs/after-e2-source-index-check.json)。TC024-final已重新接入完成两项补证，恢复见下方专项记录。

| AC/必需断言 | 独立可观察预期 | 唯一主去向/TC | ③当前事实 | 验收证据来源/有效性 | AC断言满足/下一步 |
|---|---|---|---|---|---|
| project/F-01-A1/a1 | 冷启动与模块根页返回固定总览；标题可访问，无旧物品TabBar或新增全局设置 | ③历史候选H01；原TC 001 | 本轮未选；todo004后暂停，v1.7仅重提候选 | 原③历史原件与映射保持；暂停后依赖复核见专业回执；原S/001来源见v1.6冻结稿 | 未批准不计满足；保存返程FAIL由003/A21负责，不由候选抵销；真正入口/根页返回异常再暂停并定向扩001 |
| project/F-01-A16/a1 | 四快捷各一次到对应新增，未先去首页/列表，未自动录音，四模块记录均不增加 | ③历史候选H02；原TC 001 | 本轮未选；todo004后暂停，v1.7仅重提候选 | 原③历史原件与映射保持；暂停后依赖复核见专业回执；原S/001来源见v1.6冻结稿 | 未批准不计满足；保存返程FAIL由003/A21负责，不由候选抵销；真正入口/根页返回异常再暂停并定向扩001 |
|project/F-01-A17/a1|四快捷空表/已填未保存取消均回原总览实例及滚动；无业务写入；todo草稿可重开|③本轮新测差额：R15-028-W01、R15-028-T01；原TC 028|BLOCKED（v1.9相关参数包仍有前置或证据缺口）|v1.6执行前登记；③修前PASS：C028-a1八组空/已填真实取消：同原overview pageId/scroll、零写；todo草稿重开保持；TC028-checks|新增T01跨来源/空态取消待跑；原四模块其他贡献与焦点/子层缺口不抵销|
| project/F-01-A17/a2 | 日期/单位/识别子层返回先关子层，第二次才取消表单 | 本轮未选保留；原TC 026、028 | 本轮未选；修前BLOCKED | ③修前事实，未作当前有效性批准；C026-a3单位sheet真实取消保值；C028-a10/a11三模块识别层及weight语音层先回原表单 | 周期义务不删除；未选/扩测触发见selection；原生日期picker子层返回仍未证；026原生单位二次确认取消/确认另缺 |
| project/F-01-A17/a3 | 返回后焦点回对应发起快捷，须控件级可观察证据 | 本轮未选保留；原TC 030 | 本轮未选；修前BLOCKED | ③修前事实，未作当前有效性批准；C030四快捷真实返回后、下次点击前查询控件焦点；可读名称/页面不足以校准实际焦点 | 周期义务不删除；未选/扩测触发见selection；保留AD017；需可校准控件级焦点/读屏证据 |
|project/F-01-A21/a1|四新增成功按各模块保存规则返回，总览下次显示已提交数据|③本轮新测差额：R15-002-L01、R15-003-T01、R15-004-W01、R15-031-M01；原TC 002、003、004、007、031|FAIL（v1.9相关参数包出现实际失败）|③新segment1/003-landing-timeline、R15-003-T01-added/listed与results/save-landing：保存后overview，主动view后才列表；002/004合法保存正证不抵销。原ledger001历史见before|AC不满足；todo004 P2/open由root登记；003-T02扩列表/空态，028-T01扩取消；不重跑已知总览FAIL，003今日picker旧缺口保留|
|project/F-01-A21/a2|四新增写失败留原表单/内容，无成功提示或虚增，修复故障后只写一条|③本轮新测差额：R15-010-T02、R15-012-L01、R15-029-W01；原TC 010、012、029|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前PASS：A010/012真实todo/ledger/expiry首写失败留稿且解除后唯一；C029-a2四可达来源失败留字段/来源、重试唯一；v1.7：segment1/010 failed/input-supp/second-write-boundary/cold/retry，公开返回读允许，无测试侧load/seed；044同页retry/vanished/exit另有效|原强no-intermediate-read/冷后不重输附加要求撤销并保历史；不签无读缓存或冷后草稿。待独立视觉/未跑模块贡献，完整AC不由局部PASS核销|
|project/F-01-A25/a1|今日10分+20分支出、10000分收入显示¥0.30/¥100.00及3笔；昨天及月筛选不影响|③本轮新测差额：R15-031-M01；原TC 031|BLOCKED（v1.9相关参数包仍有前置或证据缺口）|v1.6执行前登记；③修前PASS：C031-reconciled-checks：21时点独立算式全匹配；当日10+20分支出/10000分收入、昨天排除及历史月返回|v1.9相关参数包仍有BLOCKED；未列旧贡献/缺口保留：本行满足；TC031仍有真实清理确认缺口|
|project/F-01-A26/a1|今日未完成2/逾期1/无日1/未来1/完成今日1显示2与1；完成今日项后1，撤销后2|③本轮新测差额：R15-003-T01、R15-031-M01；原TC 003、031|FAIL（v1.9相关参数包出现实际失败）|v1.6执行前登记；③修前PASS：S003今日2→1→2/逾期1；C031-a2/a3实点完成/撤销/取消完成，含无日/未来/完成排除，独立计算全匹配|v1.9相关参数包FAIL；未列旧贡献/缺口保留：本行满足；不代签003新增日期及031原生确认|
|project/F-01-A27/a1|按业务date与同日createdAt取最近两条；历史晚补记不冒充最新；0条无0体重，1条无差值|③本轮新测差额：R15-031-M01；原TC 031|BLOCKED（v1.9相关参数包仍有前置或证据缺口）|v1.6执行前登记；③修前PASS：C031 0/1/多条、同日createdAt排序与a6昨天新增120斤；总览仍取今日67300g，21时点重算匹配|v1.9相关参数包仍有BLOCKED；未列旧贡献/缺口保留：本行满足；TC031其余原生确认仍缺|
|project/F-01-A27/a2|克先相减再转单位；编辑/删除后更新，单位立即一致|③本轮新测差额：R15-029-W02、R15-031-M01；原TC 029、031|BLOCKED（v1.9相关参数包仍有前置或证据缺口）|v1.6执行前登记；③修前BLOCKED：C029-a7真实编辑67300g/今天并回总览；C031先减克再转kg/jin、受控删除后重算均匹配|v1.9相关参数包仍有BLOCKED；未列旧贡献/缺口保留：真实删除确认链仍缺；保留有效编辑/计算贡献，不将受控确认当原生交互|
|project/F-01-A29/a1|单模块API/集合/记录字段/读取异常时该卡显示读取失败与查看出口，不把坏值显示为0/null；其他卡可用|③本轮新测差额：R15-017-T01、R15-017-T02、R15-017-L01、R15-017-L03、R15-017-W01；原TC 009、017|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前FAIL：A017 ledger坏日期/金额及todo null伪空既有FAIL；E2-TC017八mixed/三对照，其他卡/只读raw保全；weight总览卡正确报错|v1.9参数包已消费；未列旧贡献/缺口保留：保ledger002/003、todo001；weight005发生在模块首页，另新增weight F01AC14，不能混入总览已正确贡献|
|project/F-01-A29/a2|解除故障后重试/再渲染真实新读并恢复现算，零自动seed/业务写/识别/授权|③本轮新测差额：R15-009-L01、R15-009-W01、R15-009-T01；原TC 009、017|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前BLOCKED：A009四IO真实retry有效；E2-TC017-recovery-audit/checks：item同页main读1、todo重入todo读2恢复；ledger/weight重入main读0仍旧值，cold同id合法正控有效|v1.9参数包已消费；未列旧贡献/缺口保留：不得用旧newReadCount含todo读或loadError=false签主库恢复；同页目标main恢复、首读前IO/逐业务API故障边界仍缺|
|project/F-01-A30/a1|编辑、删除、完成、取消完成、局部/全清、重置演示后四卡读取当前状态；不覆盖单位/筛选/记录|③本轮新测差额：R15-029-W02、R15-031-M01；原TC 015、018、021、029、031|BLOCKED（v1.9相关参数包仍有前置或证据缺口）|v1.6执行前登记；③修前BLOCKED：A015、B018/021、C029/031与E1编辑删除、E2-031新增21真overview时点适用计算全匹配；误标home快照剔除；todo错误态归017|v1.9相关参数包仍有BLOCKED；未列旧贡献/缺口保留：真实删除/清除/局部全清确认仍缺；不以聚合数匹配代签数据保全失败|
| project/F-01-A35/a1 | 待办/记账/体重设置进入统一中心对应分组；返回原来源状态，不跳expiry | 本轮未选保留；原TC 018、028 | 本轮未选；修前PASS | ③修前事实，未作当前有效性批准；B018-a3三表单真实回栈顶原值；C028-a2三个设置入口到对应分组再返原状态，未跳expiry | 周期义务不删除；未选/扩测触发见selection；本行满足；关联TC018/028仍有其他必需缺口 |
| expiry/F-01-AC-03/a1 | 非法JSON原文先保全且读回一致，成功恢复显示提示/空态，再次启动不重复提示 | 本轮未选保留；原TC 011 | 本轮未选；修前BLOCKED | ③修前事实，未作当前有效性批准；A/011-a1-recovery-check/second-cold/cleanup-check：坏JSON副本exact、空态、下一用户保存清副本；AV04首次提示PASS | 周期义务不删除；未选/扩测触发见selection；第二次不重复提示未证；备份写失败/读回失败/重置失败缺启动前注入；正常不代签失败保全 |
| expiry/F-01-AC-03/a2 | 合法JSON但items非数组的旧DoD20“保副本并重置”与当前A29/IF-05“模块错误不覆盖”存在基准冲突；原文必须保留，业务终态待主理人确认适用规则 | 本轮未选保留；原TC 011 | 本轮未选；修前BLOCKED | ③修前事实，未作当前有效性批准；A/011-a1-conflict-observation/preservation：items非数组实际重置、原文副本exact；仅记事实 | 周期义务不删除；未选/扩测触发见selection；Q-TR-001仍需主理人处理适用基准；不由实现选择业务终态 |
| expiry/F-04-AC-01/a1 | 分类全列表/每类物品数、默认三类固定在前且不可改名、自定义新建入口与创建时间倒序正确 | ③历史候选H03；原TC 007 | 本轮未选；修前PASS | ③历史候选待终裁，非新执行；A/007-a1-categories-before/created、final-check；AV01默认三类无编辑控件PASS | 候选不计满足；root初核history-candidate-audit，选择依据见selection；原行证据满足；007/016原范围PASS保留，新增参数未跑使当前TC门槛待完成 |
| expiry/F-04-AC-01/a2 | 自定义重命名可用；PRD§6.4名称1–10字且同名不得产生重复，跨入口竞争也保持唯一 | ③历史候选H05；原TC 016 | 本轮未选；修前PASS | ③历史候选待终裁，非新执行；A/016-a1-same/different/rename-check与length-check；第二事件在release前；0/1/10/11边界 | 候选不计满足；root初核history-candidate-audit，选择依据见selection；本行满足；11字符实际被maxlength截为10，不宣称接受11字符 |
| expiry/F-04-AC-03/a1 | 来源物品表单的分类弹层取消/遮罩/适用返回均保草稿及原分类，不创建分类 | ③历史候选H04；原TC 007 | 本轮未选；修前PASS | ③历史候选待终裁，非新执行；A/007-a1-cancel/mask：字段逐值相同、无类别新增；自绘sheet无独立返回控件 | 候选不计满足；root初核history-candidate-audit，选择依据见selection；适用取消/遮罩均满足；不伪造不适用独立返回分支 |
| expiry/F-04-AC-03/a2 | 创建写失败留分类名称可重试，失败没有新增；重试只建一条 | ③历史候选H06；原TC 016 | 本轮未选；修前PASS | ③历史候选待终裁，非新执行；A/016-a1-create-check/fail-hook-log：首写失败保名称/0新增，真实重试只1条 | 候选不计满足；root初核history-candidate-audit，选择依据见selection；原行满足；受控wx写失败，非设备介质故障；016新增坏源参数未跑 |
| expiry/F-05-AC-11/a1 | 全清确认明示四模块、共享密钥及不可恢复；取消零写且所有已存数据/临时态保留 | 本轮未选保留；原TC 021 | 本轮未选；修前BLOCKED | ③修前事实，未作当前有效性批准；B021及E2 mixed取消K6/独立草稿/cold exact；确认参数有全量范围，E2成功说明独立视觉PASS | 周期义务不删除；未选/扩测触发见selection；实际原生文案/取消/确认交互仍缺，成功说明不是原生确认截图 |
|expiry/F-05-AC-11/a2|失败保全部模块、密钥、损坏副本、草稿/识别/详情；恢复未完如实阻断，不显示已清空|③本轮新测差额：R15-024-Q01、R15-024-Q02、R15-024-T03；原TC 022、023、024|FAIL（v1.9相关参数包出现实际失败）|v1.6执行前登记；③修前FAIL：B故障矩阵有效；E2 022的21标签/023六中断均保护；024-todo-confirmation准入完成写先滤null，随后清理fail补偿/cold保持已缺状态|v1.9相关参数包FAIL；未列旧贡献/缺口保留：todo003：本TC组合未保原坏旁记录，不能归因清理动作本身删null；原生确认仍缺，其他合法数据保护正证保留|
|expiry/F-05-AC-12/a1|全清成功留设置完成，四模块为空、仅默认分类、weight默认设置、共享密钥及损坏副本清除|③本轮新测差额：R15-021-E01；原TC 021|BLOCKED（v1.9相关参数包仍有前置或证据缺口）|v1.6执行前登记；③修前BLOCKED：B021原成功终态；E2-021-success三时点六键无/草稿空；cold正常bootstrap空main/prefs，业务仍空；E2V021完成说明PASS|v1.9相关参数包仍有BLOCKED；未列旧贡献/缺口保留：原coldStorageExact=false是默认初始化，非旧业务复活；真实原生确认未证|
| expiry/F-05-AC-12/a2 | 成功后旧详情、草稿、识别结果/迟到回调失效，不能复活业务记录 | 本轮未选保留；原TC 019、020、021 | 本轮未选；修前BLOCKED | ③修前事实，未作当前有效性批准；B详情失效、020受控24清理/4新会话/4确认；E2成功清空草稿与新表空，旧业务无冷复活 | 周期义务不删除；未选/扩测触发见selection；019成功清后合法旧undo事件不可达，真实确认与041外部服务独立缺口 |
|expiry/F-07-AC-04/a1|App备份为紧凑JSON，既有11键加todo共12键，schema与当前库一致，四模块当前数据完整|③本轮新测差额：R15-008-E01；原TC 008|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前PASS：A/008-a2-export-check：合法数值updatedAt、12紧凑键/schema5、四库逐值一致|v1.9参数包已消费；未列旧贡献/缺口保留：本行满足；a1不规范fixture的同构误判已撤回；a2有效|
|expiry/F-07-AC-04/a2|读库错误/恢复未完拒绝假空备份，显示可恢复出口|③本轮新测差额：R15-025-T01、R15-025-T02、R15-025-L01、R15-025-L02、R15-025-Q01、R15-025-Q02、R15-025-Q03；原TC 025|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前FAIL：B025 App/独立mixed过滤后成功todo002；E1纯null无copy入口仅辅助伪空，不制造payload；E1同页ledger修正后仍无新读expiry001|v1.9参数包已消费；未列旧贡献/缺口保留：合法备份正证保留；修复后回原两出口完整性/恢复按钮链，不以hasRetry=false作理由|
| expiry/F-07-AC-06/a1 | 有效主库冷启deviceId保持；损坏恢复沿用prefs的旧deviceId，恢复前后相同 | 本轮未选保留；原TC 011 | 本轮未选；修前PASS | ③修前事实，未作当前有效性批准；A/011-a1-valid-check/recovery-check/cleanup-check：有效库冷启及坏JSON沿prefs旧deviceId均相同 | 周期义务不删除；未选/扩测触发见selection；本行证据满足；关联必需TC011仍BLOCKED，AC暂不核销 |
| expiry/F-07-AC-10/a1 | 全清成功损坏副本不存在；失败时副本原文仍在，不提前丢失 | 本轮未选保留；原TC 021、022 | 本轮未选；修前BLOCKED | ③修前事实，未作当前有效性批准；B021/022与E2 clear-matrix-independent-audit：19保留支原五键及副本exact、第二写/cold精确；两落盘支即时六空/cold无旧业务 | 周期义务不删除；未选/扩测触发见selection；受控处理完成；真实原生确认仍缺 |
|expiry/F-07-AC-12/a1|App备份含ledgerEntries与同构todo，不含aiKey/deviceId/defaultTool/内部恢复日志|③本轮新测差额：R15-008-E01、R15-025-T01、R15-025-T02、R15-025-L01、R15-025-Q01；原TC 008、025|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前FAIL：A008合法备份正证保留；B025合法不含key/journal/副本，但todo坏条被过滤后假完整成功；todo-002|v1.9参数包已消费；未列旧贡献/缺口保留：修复后分别回归合法与坏源；正常正证不能抵销本行FAIL|
| expiry/F-07-AC-13/a1 | 全清取消/失败后模块、密钥、草稿、识别结果及详情引用保持，不显示已清空 | 本轮未选保留；原TC 021、022、023 | 本轮未选；修前BLOCKED | ③修前事实，未作当前有效性批准；B/E2 cancel/fail raw与临时态保全；E2 6中断/坏未知日志，prepare尚未持久journal，余阶段恢复原五键；真实retry解除 | 周期义务不删除；未选/扩测触发见selection；保prepare无journal实际边界，不编造持久恢复日志；真实原生确认仍缺 |
|expiry/F-07-AC-14/a1|全清成功真实空态；旧详情/草稿/识别回调不复活；恢复未知期间不得冒称成功|③本轮新测差额：R15-021-E01；原TC 019、020、021、023|BLOCKED（v1.9相关参数包仍有前置或证据缺口）|v1.6执行前登记；③修前BLOCKED：B020迟到回调；E2 021/023冷空业务不复活，022-final-unknown提示及真实retry，E2V022 PASS|v1.9相关参数包仍有BLOCKED；未列旧贡献/缺口保留：019成功清后合法旧undo未达；真实确认缺口保留，不额外加toast外观门槛|
|ledger/F-01-AC-09/a1|读取失败进入/重试显示错误与重试，不伪空态不清数据；解除后能新读恢复|③本轮新测差额：R15-017-L01、R15-017-L02、R15-017-L03、R15-017-L04、R15-017-L05、R15-009-L01；原TC 009、017|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前FAIL：A017/E2坏金额伪0、坏日期无未知组，ledger002/003；E2目标main重入0读且旧缓存，cold合法正控，raw零写|v1.9参数包已消费；未列旧贡献/缺口保留：修复本缺陷及目标同页恢复；数字字符串可可靠计算的模块正控不与总览整数验证混同|
| ledger/F-01-AC-10/a1 | 全库1笔删除取消原账仍在；成功回全空态 | 本轮未选保留；原TC 002 | 本轮未选；修前BLOCKED | ③修前事实，未作当前有效性批准；S/002原生cancel/confirm回执未dismiss，实际仍1笔；早期“确认后空”模板错误已撤回 | 周期义务不删除；未选/扩测触发见selection；需可靠原生确认路径验证取消/成功，不将002路由FAIL传为删除FAIL |
|ledger/F-01-AC-10/a2|删除写失败原账仍在；下一次无关设置成功及冷读仍保同id/金额|③本轮新测差额：R15-012-L02；原TC 012|BLOCKED（v1.9相关参数包仍有前置或证据缺口）|v1.6执行前登记；③修前BLOCKED：A012受控删除；E2 delete-mixed-a2 cancel/fail/secondDND/cold全exact，成功只移目标；a1错selector无删除已撤回|v1.9相关参数包仍有BLOCKED；未列旧贡献/缺口保留：原生取消/确认仍缺；受控数据事务完成|
|ledger/F-02-AC-10/a1|本月合法新增回本月首页，计数+1且正确日期组可见，排序不乱|③本轮新测差额：R15-002-L01；原TC 002|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前FAIL：S/002-saved与after-save-settled：1条amountFen12345，实际overview单页；E2E-BUG-ledger-001|v1.9参数包已消费；未列旧贡献/缺口保留：修复后从真实总览快捷复现并核本月首页/同id/排序|
|ledger/F-02-AC-11/a1|保存写失败提示重试、全部字段保留且无新账；解除后重试仅保存一笔|③本轮新测差额：R15-012-L01；原TC 012|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前PASS：A/012-a1-ledger-input/ledger-check/fail-hook-log：失败保金额/分类/日/备注，重试唯一|v1.9参数包已消费；未列旧贡献/缺口保留：本行证据满足；TC012原生删除仍BLOCKED，AC暂不核销|
|ledger/F-02-AC-12/a1|快速连点保存仅写1条，保存中不可重复提交|③本轮新测差额：R15-012-L01；原TC 012|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前PASS：A/012-a1-double-held/ledger-check/double-hook-log：真实两tap均在首写hold期，只1次写/1条|v1.9参数包已消费；未列旧贡献/缺口保留：本行证据满足；TC012仍BLOCKED，AC暂不核销|
|todo/F-03-AC-01/a1|完成提交后原段移除、已完成计数+1、撤销条出现；挂起/失败不能形成持久成功|③本轮新测差额：R15-003-T01、R15-013-T02；原TC 003、013|FAIL（v1.9相关参数包出现实际失败）|v1.6执行前登记；③修前PASS：S/003真实完成移段/计数/撤销条；A/013-a1-success/fail-check：挂起/失败无持久假成功|v1.9相关参数包FAIL；未列旧贡献/缺口保留：两TC贡献齐备；003整体新建日期BLOCKED，AC暂不核销|
|todo/F-03-AC-02/a1|持久完成后5秒内撤销，同id回原分段、计数还原、撤销条消失|③本轮新测差额：R15-003-T01、R15-014-T03；原TC 003、014|FAIL（v1.9相关参数包出现实际失败）|v1.6执行前登记；③修前BLOCKED：S/003真实1675ms撤销；A/014-a1-normal-check weekly5秒内撤销均有效|v1.9相关参数包FAIL；未列旧贡献/缺口保留：014原定4999边界探针未控制业务时钟；保BLOCKED，不以普通<5秒替代|
|todo/F-03-AC-03/a1|超过5秒撤销条消失，任务仍在已完成段，重启不回滚|③本轮新测差额：R15-014-T03；原TC 014|BLOCKED（v1.9相关参数包仍有前置或证据缺口）|v1.6执行前登记；③修前PASS：A/014-a2-real-*：真实等待5300ms+操作，条消失、同id仍done且冷读可见|v1.9相关参数包仍有BLOCKED；未列旧贡献/缺口保留：本行满足；014精确边界仍BLOCKED，AC暂不核销|
|todo/F-03-AC-04/a1|每周重复任务完成生成一条同名source=repeat后继，并提示已生成下一条|③本轮新测差额：R15-014-T03；原TC 014|BLOCKED（v1.9相关参数包仍有前置或证据缺口）|v1.6执行前登记；③修前PASS：A/014-a1-normal-check：weekly仅1同名source=repeat后继due11-26，生成提示|v1.9相关参数包仍有BLOCKED；未列旧贡献/缺口保留：本行满足；014整体BLOCKED，AC暂不核销|
|todo/F-03-AC-05/a1|已完成展开取消完成后，按dueISO回未完成段，计数减1|③本轮新测差额：R15-014-T03；原TC 014|BLOCKED（v1.9相关参数包仍有前置或证据缺口）|v1.6执行前登记；③修前PASS：A/014真实done行展开取消完成，doneCount1→0，同id按日期回today|v1.9相关参数包仍有BLOCKED；未列旧贡献/缺口保留：本行满足；014整体BLOCKED，AC暂不核销|
|todo/F-03-AC-06/a1|重复任务5秒内撤销同时移除该次生成的后继，其他记录不变|③本轮新测差额：R15-014-T03；原TC 014|BLOCKED（v1.9相关参数包仍有前置或证据缺口）|v1.6执行前登记；③修前PASS：A/014-a1-normal-check：撤A只去当次后继；撤B保A既有后继及其他原条|v1.9相关参数包仍有BLOCKED；未列旧贡献/缺口保留：本行满足；014整体BLOCKED，AC暂不核销|
|todo/F-03-AC-07/a1|勾选完成为一步，无确认弹窗|③本轮新测差额：R15-003-T01；原TC 003|FAIL（v1.9相关参数包出现实际失败）|v1.6执行前登记；③修前PASS：S/003真实checkbox一步完成，无确认弹窗|v1.9相关参数包FAIL；未列旧贡献/缺口保留：本行满足；003新建日期仍BLOCKED，AC暂不核销|
|todo/F-03-AC-08/a1|已完成勾选框操作无效果；长期恢复须走取消完成|③本轮新测差额：R15-014-T03；原TC 014|BLOCKED（v1.9相关参数包仍有前置或证据缺口）|v1.6执行前登记；③修前PASS：A/014真实done勾选框tap前后todo原文完全一致；长期恢复走展开取消|v1.9相关参数包仍有BLOCKED；未列旧贡献/缺口保留：本行满足；014整体BLOCKED，AC暂不核销|
| todo/F-03-AC-10/a1 | 当前tab最后一条完成后显示筛选空态及撤销；4999ms可回、5000ms不再快速撤销但可取消完成 | 本轮未选保留；原TC 014 | 本轮未选；修前BLOCKED | ③修前事实，未作当前有效性批准；A/014末项完成空sections+undo，真实>5秒及长期取消PASS；clock4999/5000-check作废 | 周期义务不删除；未选/扩测触发见selection；需同业务计时域有效时钟；两探针不是产品FAIL，也不能签边界PASS |
|todo/F-03-AC-11/a1|连续完成A/B只撤销最新B及其后继，不损A；并发独立页修改均保留|③本轮新测差额：R15-013-T02、R15-014-T03；原TC 013、014|BLOCKED（v1.9相关参数包仍有前置或证据缺口）|v1.6执行前登记；③修前PASS：A/013详情A→既有列表B实际并发及冷读；014连续完成只撤最新B/后继；segment2/013-T02-page2-loading无B；same-page-supp overlap/after/cold/retry证A fail、B success、cold保全|同页两行不能代原并发独立页；原双页义务保留，014连续完成贡献独立|
| todo/F-03-AC-11/a2 | 清除已完成/清空后触发旧撤销，目标及后继均不复活，计数一致 | 本轮未选保留；原TC 015、019 | 本轮未选；修前BLOCKED | ③修前事实，未作当前有效性批准；A015旧undo不可达；B019-a2清取消/失败后370/340ms真实撤销有效 | 周期义务不删除；未选/扩测触发见selection；清成功后旧有效事件仍不可达；a1在7448–7465ms的旧tap无效，不当PASS或FAIL |
|todo/F-03-AC-12/a1|完成/撤销/取消完成分别写失败，原条/后继/计数不变，无假成功，重试可用|③本轮新测差额：R15-013-T02、R15-014-T04、R15-014-T05；原TC 013、014|BLOCKED（v1.9相关参数包仍有前置或证据缺口）|v1.6执行前登记；③修前PASS：A/013完成首写fail与下一合法写；014-a1-undo/uncomplete-*撤销/取消失败均保原条/后继/计数且可重试|v1.9相关参数包仍有BLOCKED；未列旧贡献/缺口保留：三失败变体齐备；014整体BLOCKED，AC暂不核销|
|todo/F-07-AC-01/a1|本机3条时设置待办分组显示3条与导出/清空两动作|③本轮新测差额：R15-008-E01；原TC 008|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前PASS：A/008-a1-entry-groups及AV02：设置本机3条、导出/清空两动作|v1.9参数包已消费；未列旧贡献/缺口保留：本行满足；008 PASS|
|todo/F-07-AC-03/a1|App备份todo与存储同构且updatedAt不重写，不含识别密钥|③本轮新测差额：R15-008-E01；原TC 008|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前PASS：A/008-a2-export-check：数字updatedAt1795084800123不改，todo信封deepEqual、合成key缺失|v1.9参数包已消费；未列旧贡献/缺口保留：本行满足；a1 ISO updatedAt/repeat=none夹具结论撤回，不混用|
|todo/F-07-AC-04/a1|清空待办成功只移除todo；其他三模块数据、草稿、识别密钥保持|③本轮新测差额：R15-018-T01；原TC 018|BLOCKED（v1.9相关参数包仍有前置或证据缺口）|v1.6执行前登记；③修前BLOCKED：B018三其他表单真实返回；E2局部mixed三支cold exact，成功仅todo与其草稿清除、其他五键exact|v1.9相关参数包仍有BLOCKED；未列旧贡献/缺口保留：真实原生确认待补；未扩大为其他库草稿被清|
|todo/F-07-AC-06/a1|完成一条后重启仍已完成，跨页操作不丢其他合法更新|③本轮新测差额：R15-003-T01、R15-013-T02；原TC 003、013|FAIL（v1.9相关参数包出现实际失败）|v1.6执行前登记；③修前PASS：S/003-a2-cold-read/done-list；A/013-a1-success/fail-check冷读独立更新均保留|v1.9相关参数包FAIL；未列旧贡献/缺口保留：贡献齐备；003整体BLOCKED，AC暂不核销|
|todo/F-07-AC-07/a1|新增写失败提示保存失败并保字段，列表无该条，故障解除后可保存|③本轮新测差额：R15-010-T01、R15-010-T02；原TC 010|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前PASS：A/010-a1-save-check与AV03：失败提示/真实input保稿，无再输入重试仅1条；真缺键新增；v1.7：segment1/010 failed/input-supp/second-write-boundary/cold/retry，公开返回读允许，无测试侧load/seed；044同页retry/vanished/exit另有效|原强no-intermediate-read/冷后不重输附加要求撤销并保历史；不签无读缓存或冷后草稿。待独立视觉/未跑模块贡献，完整AC不由局部PASS核销|
|todo/F-07-AC-10/a1|局部清空取消/失败保记录、未存草稿、有效撤销/识别状态；成功失效todo且不伤其他模块/密钥|③本轮新测差额：R15-018-T01；原TC 018、020|BLOCKED（v1.9相关参数包仍有前置或证据缺口）|v1.6执行前登记；③修前BLOCKED：B018/020有效草稿/识别及取消失败；E2局部mixed cancel/fail raw/草稿exact，success只清todo；019随后undo删null另归A30/a2；segment2/018-T01-a4-list-cancel/fail-check：rawClearExact/realForm/value/explicit/noCold均true；三表单与cold另原件|先核清理原文、后同id修可读源取同会话续稿，不能拿早取overview false判丢稿或冷后续稿；真实native与图独立保留|
|todo/F-07-AC-10/a2|成功后真实返回各原表单、重开todo空新增；草稿不复活|③本轮新测差额：R15-018-T01；原TC 018|BLOCKED（v1.9相关参数包仍有前置或证据缺口）|v1.6执行前登记；③修前BLOCKED：B018-a3三表单实际回栈顶原值；E2成功todo新表空/其他库保留；segment2/018-T01-a4-list-cancel/fail-check：rawClearExact/realForm/value/explicit/noCold均true；三表单与cold另原件|先核清理原文、后同id修可读源取同会话续稿，不能拿早取overview false判丢稿或冷后续稿；真实native与图独立保留|
| todo/F-07-AC-10/a3 | 清后触发旧撤销与迟到识别，原任务和临时结果不复活 | 本轮未选保留；原TC 019、020 | 本轮未选；修前BLOCKED | ③修前事实，未作当前有效性批准；B020受控旧识别清后不回填、新会话正常；019取消失败当前undo有效 | 周期义务不删除；未选/扩测触发见selection；019清成功旧撤销合法事件尚未实际触发；不以undo=null替代 |
|todo/F-07-AC-11/a1|清除已完成确认准确含早于7天的2条；仅删完成，保未完成1及新建草稿A，留合法出口|③本轮新测差额：R15-015-T01；原TC 015|BLOCKED（v1.9相关参数包仍有前置或证据缺口）|v1.6执行前登记；③修前BLOCKED：A015合法清完成保护；E2 mixed取消/失败exact、成功保合法未完成C及独立草稿；旁null被过滤见A30/a2 FAIL|v1.9相关参数包仍有BLOCKED；未列旧贡献/缺口保留：原生确认/成功清后合法旧undo缺口保留；todo003不被合法对象正证抵销|
|todo/F-07-AC-14/a1|全清成功后待办真实空态，旧草稿、临时识别及撤销引用失效|③本轮新测差额：R15-021-E01；原TC 019、020、021|BLOCKED（v1.9相关参数包仍有前置或证据缺口）|v1.6执行前登记；③修前BLOCKED：B021全清后todo空/草稿清，020旧识别无效且新会话正常|v1.9相关参数包仍有BLOCKED；未列旧贡献/缺口保留：019成功后旧撤销未证；原生确认仍缺|
|weight/F-02-AC-01/a1|新表数值空、今日、偏好单位，保存禁用；不同会话不残留编辑态|③本轮新测差额：R15-004-W01、R15-029-W07；原TC 004、026、029|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前PASS：S004新表默认；C026未触碰空表采用新pref，已有值/显式空jin保持；C029编辑后cold新表空/今日/prefkg|v1.9参数包已消费；未列旧贡献/缺口保留：本行满足；026原生确认及029其他缺陷阻止整TC核销|
|weight/F-02-AC-03/a1|67.5公斤保存后新读weightG=67500，onShow往返不改数值与单位|③本轮新测差额：R15-004-W01、R15-026-W01；原TC 004、026、027|BLOCKED（v1.9相关参数包仍有前置或证据缺口）|v1.6执行前登记；③修前PASS：S004 67.5kg=67500g；C026已有kg往返不变且唯一67500g；C027受控候选回填/既有135斤保护后唯一67500g|v1.9相关参数包仍有BLOCKED；未列旧贡献/缺口保留：本行满足；候选受控录音/响应、零外发，不外推041真实服务|
|weight/F-02-AC-04/a1|135斤保存后新读weightG=67500，精确换算且只保存一次|③本轮新测差额：R15-026-W01；原TC 004、026|BLOCKED（v1.9相关参数包仍有前置或证据缺口）|v1.6执行前登记；③修前BLOCKED：S004 135斤=67500g；C026-a2受控二次确认取消后135斤经onShow保留、唯一67500g|v1.9相关参数包仍有BLOCKED；未列旧贡献/缺口保留：真实原生单位确认取消仍未操作；受控客户端值保护正证保留|
| weight/F-02-AC-11/a1 | 135斤改公斤弹二次确认并说明135将表示135公斤；取消数值/单位均保留 | 本轮未选保留；原TC 026 | 本轮未选；修前BLOCKED | ③修前事实，未作当前有效性批准；C026-a4原生确认已显示；CV01文案“切到 公斤 后，135 将表示135公斤。确定？”PASS；受控取消保原值 | 周期义务不删除；未选/扩测触发见selection；可见文案不证明真实取消/确认；原生动作仍需补证 |
|weight/F-02-AC-15/a1|首页来源保存回首页，新记录可见计数+1；历史补记不冒充今日|③本轮新测差额：R15-004-W01；原TC 004、031|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前PASS：S004首页来源新增回weight/index且count1→2；C031-a6真实昨天快捷120斤，最新仍今日67300g|v1.9参数包已消费；未列旧贡献/缺口保留：本行满足；历史补记未冒充今日，031原生确认缺口独立保留|
|weight/F-02-AC-16/a1|落盘失败留全部已填内容和来源，提示重试；再次保存仅1条|③本轮新测差额：R15-029-W01；原TC 029|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前PASS：C029-a1编辑与a2四可达新增来源首写失败保输入/来源；解除后真重试各唯一，cold同对象保全|v1.9参数包已消费；未列旧贡献/缺口保留：本行失败恢复贡献满足；非空list入口受阻另归AC22/a2，不误伤已有正证|
|weight/F-02-AC-17/a1|连点保存仅1条，保存中禁用|③本轮新测差额：R15-029-W01、R15-029-W02；原TC 029|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前FAIL：C029-a4 saving=true时disabled属性/attribute字符串false；空态正控true；两次实点仅一pending/一条67500g；CV04仅判“保存中”文字PASS|v1.9参数包已消费；未列旧贡献/缺口保留：E2E-BUG-weight-003：未禁用；唯一写正证保留，未发现重复落库；修复后最小hold连点回归|
|weight/F-02-AC-20/a1|375×812视口保存按钮可见；无需先滚动即可点击合法保存|③本轮新测差额：R15-042-W01；原TC 042|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前PASS：C042-a1 scroll0/375×812(window721)，按钮rect(131,598)-(359,654)，真点后唯一67500g；CV05-R1原图按钮完整可见PASS|v1.9参数包已消费；未列旧贡献/缺口保留：原CV05因manifest写135斤而画面67.5kg为inconclusive，改卡复用同图R1通过；原判保留，不新增TC/截图|
|weight/F-02-AC-22/a1|列表滚动→新增→语音辅助返回同表单保输入，取消回来源；再新增为空/今日/偏好单位|③本轮新测差额：R15-028-W01；原TC 028|BLOCKED（v1.9相关参数包仍有前置或证据缺口）|v1.6执行前登记；③修前FAIL：C028-a4非空24条list滚动500；完整页面控件树/非button节点/实际路由无新增入口；CV03画面未见入口FAIL|v1.9相关参数包仍有BLOCKED；未列旧贡献/缺口保留：E2E-BUG-weight-002；home/空list语音返回与新表默认、stats取消保30日均正证；修复只补非空list链|
|weight/F-02-AC-22/a2|列表来源保存定位新记录；总览来源保存按规则回体重首页|③本轮新测差额：R15-029-W01、R15-029-W07；原TC 029|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前BLOCKED：C029-a2 overview/home/空list/stats失败恢复与保存各唯一，落点index/index/list/stats；空list新记录可见|v1.9参数包已消费；未列旧贡献/缺口保留：非空滚动list新增因weight-002无入口未达保存；不把未执行保存标FAIL，不以空list代签|
|weight/F-02-AC-23/a1|语音记录编辑取消零提交；再编辑保存只改该id，source/rawText/createdAt保留且edited=true|③本轮新测差额：R15-029-W02；原TC 029|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前PASS：C029-a1语音记录真实编辑取消零提交；失败→下一单位写→重试保原id/source/rawText/createdAt，edited=true、旁记录exact|v1.9参数包已消费；未列旧贡献/缺口保留：合法源编辑本行满足；额外mixed-null编辑因home loadError无目标入口BLOCKED，不能深链替代|
|weight/F-02-AC-23/a2|编辑后按新日期定位，详情按来源返回；新建不残留编辑|③本轮新测差额：R15-029-W02；原TC 029|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前PASS：C029-a1真实昨天→今天快捷编辑，回同id详情/list新日期组；cold新表空/今日/prefkg；a7真回总览同67300g|v1.9参数包已消费；未列旧贡献/缺口保留：本行满足；真实日期快捷有效，不声称任意历史picker已证|
| weight/F-03-AC-03/a1 | 无key语音入口灰态并标需密钥；点击不申请麦克风、不发识别请求 | 本轮未选保留；原TC 026 | 本轮未选；修前PASS | ③修前事实，未作当前有效性批准；C026-checks与a7：voiceOff=true、record/request=0；CV02原生画面灰色入口及需密钥PASS | 周期义务不删除；未选/扩测触发见selection；本行满足；026其他原生单位确认仍BLOCKED |
| weight/F-03-AC-19/a1 | 已有135斤、手选昨天及备注，确认67.5公斤/今天/另备注候选后整组原值保留；未触碰空字段可补 | 本轮未选保留；原TC 027 | 本轮未选；修前PASS | ③修前事实，未作当前有效性批准；C027九变体：已有135斤/昨天/手备注保留；未触碰组候选67.5kg/今天/核对编辑备注填入；真保存67500g | 周期义务不删除；未选/扩测触发见selection；原工程真实控件+受控录音/识别响应，0外发；本行满足 |
| weight/F-03-AC-19/a2 | 显式点当前单位、手动删空备注、显式选今天均保意图；取消选择不产生意图；保存失败/重试/onShow不解除保护 | 本轮未选保留；原TC 027 | 本轮未选；修前PASS | ③修前事实，未作当前有效性批准；C027显式当前jin且数值空、主动删备注、显式今天均保护；真实单位sheet取消不产生意图；失败/重试/onShow保持 | 周期义务不删除；未选/扩测触发见selection；本行满足；取消选择按真实单位sheet边界，任意系统日期picker不在本行已证范围 |
| weight/F-03-AC-20/a1 | 取消识别/另开会话/清空后旧回调无效不复活；直接保存失败留候选与来源，数据不增，重试只1条 | 本轮未选保留；原TC 020、027 | 本轮未选；修前PASS | ③修前事实，未作当前有效性批准；B020受控清理后旧回调/新会话及真实确认；C027-a4取消在途旧回调不填不写，a3-home失败保review候选/来源、重试唯一67500g | 周期义务不删除；未选/扩测触发见selection；020+027本轮客户端组合齐；真实录音/服务仍041独立BLOCKED |
|kit/F-02-AC-01/a1|压缩/拼图及共用图片链路源码零wx.request/uploadFile/识别调用；运行不触发这些网络动作|③本轮新测差额：R15-038-I01；原TC 038|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前PASS：D038-static-evidence 13文件限定依赖闭包，零request/upload/AI调用；D各真实动作网络计数0|v1.9参数包已消费；未列旧贡献/缺口保留：只读静态+当前运行约束满足；不外推真实相册|
| kit/F-02-AC-02/a1 | 真实4000×3000图片在当前IDE成功解码处理，有预览和实际文件，不白屏/崩溃 | 本轮未选保留；原TC 005 | 本轮未选；修前BLOCKED | ③修前事实，未作当前有效性批准；S/005受控chooseMedia后真实canvas产物4000×3000/73268bytes，SV005-preview PASS | 周期义务不删除；未选/扩测触发见selection；本地解码/预览已证；原TC必需真实选择器未证，不能整行/TC核销 |
| kit/F-02-AC-03/a1 | 压不到200KB时显示实测最接近值及建议，不显示已压到200KB；最多5次 | 本轮未选保留；原TC 032 | 本轮未选；修前PASS | ③修前事实，未作当前有效性批准；D032难压4000×3000真文件2136053bytes/2086KB，5档仍未达200，建议降低尺寸；DV01/02 PASS | 周期义务不删除；未选/扩测触发见selection；受控600/600/180三档另证分支，不作为真实压缩率 |
|kit/F-02-AC-04/a1|受控权限拒绝显示独立文案+去设置且保预览，系统失败不同；实际点击去设置仅调一次入口|③本轮新测差额：R15-036-I01；原TC 036|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前BLOCKED：D036拒绝与普通system失败分开、预览保留；九格1失败8未尝试/1调用，DV10/11 PASS；callback replay仅openSetting1|v1.9参数包已消费；未列旧贡献/缺口保留：真实原生“去设置”实点未证，受控回调不替代|
| kit/F-02-AC-04/a2 | 真实设备拒绝/去设置/再授权后保存，系统权限及实际相册行为符合承诺 | 本轮未选保留；原TC 040 | 本轮未选；修前BLOCKED | ③修前事实，未作当前有效性批准；本检查点尚无适用实测；原外部/控件前提缺口保留 | 周期义务不删除；未选/扩测触发见selection；按原TC解除外部/控件证据条件后执行，不从分母移除 |
|kit/F-02-AC-05/a1|离页与连续再导出只清理本次临时文件；临时目录新增差额归零，原文件不删|③本轮新测差额：R15-037-I01、R15-037-I02、R15-037-I03；原TC 037|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前PASS：D037-directory-deltas三工具两次导出/离页共44实际路径消失，usr14/work0/tmp99逐清单exact、源保留|v1.9参数包已消费；未列旧贡献/缺口保留：判定在执行席手工收尾清理前，证产品清理贡献|
| kit/F-02-AC-06/a1 | 纯逻辑置L1且裸require/单测覆盖：②工程门禁责任，③功能验收不重跑 | 有据N/A：②工程责任；保留需求 | N/A | N/A：设计师依职责评估，2026-11-19 | 不纳③业务门槛；②负责原工程证据 |
| kit/F-03-AC-01/a1 | 压缩达标/未达标均显示实测值；显示与被测真实产物一致，保存复用同一路径 | 本轮未选保留；原TC 005、032、033 | 本轮未选；修前BLOCKED | ③修前事实，未作当前有效性批准；S005真产物/显示同path；D032真难压/受控达标、D033换目标/换B/离页旧回调无效及失效path拒存已齐，DV01–03 PASS | 周期义务不删除；未选/扩测触发见selection；仅005原生选择器必需前置缺；D受控选图/相册不扩成真实系统边界 |
| kit/F-03-AC-02/a1 | 压不到目标含实测值与下一步建议，不含已压到字样；失败测量不当0KB成功 | 本轮未选保留；原TC 032 | 本轮未选；修前PASS | ③修前事实，未作当前有效性批准；D032真实未达文案/建议DV01/02 PASS；measure fail/0/NaN actualKB=null/resultPath空/disabled=true | 周期义务不删除；未选/扩测触发见selection；无0KB伪成功，真实与受控参数分别有原件 |
|kit/F-03-AC-03/a1|透明PNG转JPEG真实产物背景白且无黑边，界面显示填白提示|③本轮新测差额：R15-039-I03；原TC 039|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前PASS：D039真实300×200 JPEG3439bytes；DV12/13白底无黑边、DV14填白提示PASS|v1.9参数包已消费；未列旧贡献/缺口保留：本行满足；039平铺FAIL独立，不撤销JPEG正证|
|kit/F-03-AC-04/a1|水印平铺真实产物有逐行错位，保持预览与导出一致|③本轮新测差额：R15-039-I01、R15-039-I02；原TC 039|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前FAIL：D039完整runtime WXML仅9单点位置，无平铺；DV15仅确认画面事实，DV16单点成品未达多行错位FAIL|v1.9参数包已消费；未列旧贡献/缺口保留：kit002待修；a1 rect污染后a2单点有效导出，不称执行过平铺生成|
|kit/F-03-AC-05/a1|压缩/尺寸格式/水印导出均经过共同saveToAlbum出口，实际保存参数与产物一致|③本轮新测差额：R15-038-I01、R15-039-I01、R15-039-I02、R15-039-I03；原TC 038、039|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前PASS：D038静态共同saveToAlbum链与D032/033压缩、039尺寸格式/单点水印真文件出口同path互证|v1.9参数包已消费；未列旧贡献/缺口保留：本行出口满足；原生相册另040，平铺缺失另AC04|
|kit/F-04-AC-01/a1|3×3切图预览可见1–9行优先序号，真实导出文件顺序/命名对应，比例/余数不变形|③本轮新测差额：R15-035-I01、R15-035-I02、R15-035-I03、R15-035-I04；原TC 035|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前FAIL：D035九格503×307真文件，DV07–09序号/内容PASS、余数几何全保；实际相册参数名work跨批1→10→19而非1–9|v1.9参数包已消费；未列旧贡献/缺口保留：kit001仅本地导出命名FAIL；真实系统相册最终命名未证，内容正证保留|
|kit/F-04-AC-02/a1|9张第3张受控系统失败仍尝试余下，汇总8成1败并说明原因；全成/全败也准确|③本轮新测差额：R15-035-I01、R15-035-I02、R15-035-I03、R15-035-I04；原TC 035|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前PASS：D035-summary全成/第1失败/第3失败/全败各9出口调用，9/0、8/1、8/1、0/9准确且普通失败后继续|v1.9参数包已消费；未列旧贡献/缺口保留：客户端受控保存边界满足；真实落地另040|
| kit/F-04-AC-02/a2 | 真实系统相册按序落地；真实普通失败/权限拒绝的结果与汇总一致，未尝试量如实 | 本轮未选保留；原TC 040 | 本轮未选；修前BLOCKED | ③修前事实，未作当前有效性批准；本检查点尚无适用实测；原外部/控件前提缺口保留 | 周期义务不删除；未选/扩测触发见selection；按原TC解除外部/控件证据条件后执行，不从分母移除 |
| kit/F-04-AC-03/a1 | 3图真实调序/删除后缩略图、预览及实际文件同一顺序/数量；gap0/10/20/40均入产物 | 本轮未选保留；原TC 006 | 本轮未选；修前BLOCKED | ③修前事实，未作当前有效性批准；S/006-summary/pixel-measurements：调序CAB删A为CB，gap0/10/20/40均实物；SV三个CB判据PASS | 周期义务不删除；未选/扩测触发见selection；受控选图下交互/成品满足；原生选择器必需前置未证，006仍BLOCKED |
| kit/F-04-AC-03/a2 | 各图统一宽等比缩放且四角不裁切；小宽/非方图与宽1000→640保持同一比例 | 本轮未选保留；原TC 006、034 | 本轮未选；修前BLOCKED | ③修前事实，未作当前有效性批准；S006真实比例/四角正证；D034小63×37→32×19、大1000×600→640×384、20段8000px实际几何与DV04–06 PASS | 周期义务不删除；未选/扩测触发见selection；D034贡献完成；006原生选择器仍缺，缩显图不单独证明精确像素 |
| kit/F-04-AC-04/a1 | 20张禁继续添加；总高8000可处理，8001拦截且保存不可用、给分批说明 | 本轮未选保留；原TC 034 | 本轮未选；修前PASS | ③修前事实，未作当前有效性批准；D034 1→10→20禁添且点击0choose；100×8000/47758bytes真实成品；8001溢出分批提示/disabled且点无save | 周期义务不删除；未选/扩测触发见selection；边界与失效源重选恢复齐；受控选图外部边界披露 |
| kit/F-04-AC-05/a1 | 等分/统一宽尺寸计算在L1且有含余数单测：②工程门禁责任，③不重跑 | 有据N/A：②工程责任；保留需求 | N/A | N/A：设计师依职责评估，2026-11-19 | 不纳③业务门槛；②负责原工程证据 |
| todo/F-07-AC-10/a4 | 真实服务在途识别于局部清空后不可回填（AD016真实边界）；失败/取消仍保该会话有效性 | 本轮未选保留；原TC 041 | 本轮未选；修前BLOCKED | ③修前事实，未作当前有效性批准；本检查点尚无适用实测；原外部/控件前提缺口保留 | 周期义务不删除；未选/扩测触发见selection；按原TC解除外部/控件证据条件后执行，不从分母移除 |
| expiry/F-07-AC-14/a2 | 真实服务迟到结果于全清成功后不可回填四模块（AD016真实边界） | 本轮未选保留；原TC 041 | 本轮未选；修前BLOCKED | ③修前事实，未作当前有效性批准；本检查点尚无适用实测；原外部/控件前提缺口保留 | 周期义务不删除；未选/扩测触发见selection；按原TC解除外部/控件证据条件后执行，不从分母移除 |

## v1.2新增断言与主去向（35行）

原97行的编号、预期及TC去向保持原样；以下35行全为新增扩测义务，引用原始需求条款，不伪造源AC。新源AC16个已在源表标记；其中既有AC新增a编号13行，新AC所属22行；源AC数与断言行数并非一一关系，逐行以下表为准。043–048正式编号来源见[design-expansion-2](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/dispatch/design-expansion-2.md)。历史PASS只证明原参数；新增行状态单独计，不与原行重复。

| AC/必需断言 | 独立可观察预期 | 唯一主去向/TC | ③当前事实 | 验收证据来源/有效性 | AC断言满足/下一步 |
|---|---|---|---|---|---|
|project/F-01-A29/a3|四模块各1坏+1合法记录时不静默删坏条伪零；真空/合法旧字段/合法dueISO空值对照不误伤；同页恢复新读、原文不被只读覆盖|③本轮新测差额：R15-017-T01、R15-017-T02、R15-017-T03、R15-017-T04、R15-017-L02、R15-017-L04、R15-017-L05、R15-017-W02、R15-017-W03、R15-009-T01；原TC 009、017|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前FAIL：E2 TC017八mixed/三对照：ledger/todo既有假零/伪空FAIL；raw零写；合法空due/真空/旧字段保留；item retry main1/todo重入2；v1.7 segment1/T04-check及side-normalization：读取raw exact/零写；合法写仅旁未完成B补缺省doneAt:null，已有字段与成员保留|原138独立预期不变；仅该限定兼容语义PASS，不声称写后字节exact；ledger/weight及新读剩余贡献续测|
|project/F-01-A21/a3|四模块坏源下不以新增偷偷覆盖原库；解除读故障后仅新增1条；新增首写失败后下一合法写与冷读保其他对象原值|③本轮新测差额：R15-010-T01、R15-010-T02、R15-010-T03、R15-012-L01；原TC 002、003、004、007、010、012、029|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前FAIL：C004/029 weight保护齐；E2 ledger新增/secondDND/cold与expiry007直接mixed唯一新增保原文；todo010首fail后第二正常写或直接mixed新增过滤null/cold缺；v1.7：segment1/010 failed/input-supp/second-write-boundary/cold/retry，公开返回读允许，无测试侧load/seed；044同页retry/vanished/exit另有效|原强no-intermediate-read/冷后不重输附加要求撤销并保历史；不签无读缓存或冷后草稿。待独立视觉/未跑模块贡献，完整AC不由局部PASS核销|
|project/F-01-A30/a2|坏源恢复后完成/撤销/取消完成/清除已完成，四卡与当前同id新读一致，不潜伏丢其他对象|③本轮新测差额：R15-013-T01、R15-014-T01、R15-014-T02、R15-015-T01、R15-019-T01、R15-031-M01；原TC 013、014、015、019、031|BLOCKED（v1.9相关参数包仍有前置或证据缺口）|v1.6执行前登记；③修前FAIL：C031恢复聚合；E2 013/014第二C正常写滤null、015成功清完成滤null、019取消失败清理后真实undo滤null，cold确认；031可用卡现算匹配|v1.9相关参数包仍有BLOCKED；未列旧贡献/缺口保留：todo003数据保全FAIL；合法目标/后继/草稿正证保留，原生与清后旧事件独立缺|
|project/F-01-A29/a4|坏记录存在时真实设置/单位/内部提醒写不得顺带把坏条过滤落盘；解除后只提交该动作允许字段，其余业务对象原文保全|③本轮新测差额：R15-024-Q01、R15-024-Q02、R15-047-E01、R15-012-L02、R15-026-W01；原TC 012、024、026、031、047|BLOCKED（v1.9相关参数包仍有前置或证据缺口）|v1.6执行前登记；③修前BLOCKED：C026/031坏weight单位、E2 ledger012 dnd设置、024统计off的业务records均保全；E1 047 mixed null首页读保护，阈值写/cold exact|v1.9相关参数包仍有BLOCKED；未列旧贡献/缺口保留：坏null内部scan hit0不可达仍缺；合法源内部失败潜伏写为F06AC01/a3 FAIL，统计关闭事件为新增F05AC04，不混同原记录保全|
|todo/F-03-AC-12/a2|todo null+合法任务混合参数下完成/撤销/取消完成首次写失败及下一合法写不丢未操作对象、后继与计数不假变|③本轮新测差额：R15-013-T01、R15-014-T01、R15-014-T02；原TC 013、014|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前FAIL：E2 todo-state-confirmation complete/undo/uncomplete各首故障1/其他0；原tasks exact、失败动作未潜伏，但第二C正常完成过滤null/cold仍缺；segment2/013-T01与014-T02的A/C-reject-check、各cold-check均exact/zeroWrites，repair仅A/Cexact/count真|错误列表隐藏C时用独立合法预开C换坏源拒写有效；不声称同一链或坏源hit0写故障回滚；合法fail链按原013/014其他成员|
| expiry/F-04-AC-03/a3 | 物品含坏记录时分类创建失败/重试与第二合法写不潜伏过滤物品，名称/同名约束及分类唯一性保持 | ③历史候选H07；原TC 016 | 本轮未选；修前PASS | ③历史候选待终裁，非新执行；E2 TC016 mixed管理页读错误无new；真实新增表单sheet首fail保名/原文、阈值第二写/cold exact、retry唯一/同名不增，合法恢复改名原id | 候选不计满足；root初核history-candidate-audit，选择依据见selection；既定创建参数完成；不假称坏源管理页入口可用，A长度/竞争正证保留 |
|ledger/F-01-AC-10/a3|坏记录与合法账并存时删除合法目标取消/失败不改任何原文，下一设置写仍保坏条与目标；确认成功仅删除目标|③本轮新测差额：R15-012-L02；原TC 002、012|BLOCKED（v1.9相关参数包仍有前置或证据缺口）|v1.6执行前登记；③修前BLOCKED：E2 TC012-delete-mixed-a2坏金额旁账+合法目标，cancel/fail/secondDND/cold exact，成功只删目标|v1.9相关参数包仍有BLOCKED；未列旧贡献/缺口保留：受控处理完成；真实原生确认缺，a1错selector不算产品失败|
|project/F-01-A30/a3|含坏记录源的局部/全清取消失败精确保全；成功只清明示范围，恢复未知不伪成功；其他模块无静默清洗|③本轮新测差额：R15-018-T01、R15-021-E01；原TC 018、021、022、023|BLOCKED（v1.9相关参数包仍有前置或证据缺口）|v1.6执行前登记；③修前BLOCKED：E2单一四模块mixed局部/全清六支、022的21故障/023六阶段全执行；19保留支精确、两落盘支cold空业务；BV/E2V完成/未知判据齐|v1.9相关参数包仍有BLOCKED；未列旧贡献/缺口保留：仅原生确认缺；冷bootstrap main/prefs不等于旧业务复活，prepare无journal事实保留|
|todo/F-07-AC-03/a2|App备份遇整条null或null+合法任务不得过滤后成功；保全原数据或明确拒绝不完整导出|③本轮新测差额：R15-025-T01、R15-025-T02；原TC 025|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前FAIL：B025-a1-todo-null/null-mixed与a5；BV07 FAIL；E2E-BUG-todo-002|v1.9参数包已消费；未列旧贡献/缺口保留：旧a1合法导出由008证明；本次坏源反例独立保留|
|todo/F-07-AC-02/a1|本机合法3条经设置→独立导出页→真实复制，捕获JSON含全部3条与同id字段，不含识别密钥|③本轮新测差额：R15-025-T04；原TC 025|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前PASS：E1-TC025合法3任务真实设置→独立导出→copy；受控clipboard1，全id字段同构，无key、原文不变|v1.9参数包已消费；未列旧贡献/缺口保留：客户端复制边界满足，无真实外发|
|todo/F-07-AC-05/a1|独立合法JSON为存储同构version/tasks/updatedAt另加exportedAt，不重写数据时间或掉存量字段|③本轮新测差额：R15-025-T04；原TC 025|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前PASS：E1 TC025-checks合法3条tasks/version/updatedAt同源，仅exportedAt新增，rawExact|v1.9参数包已消费；未列旧贡献/缺口保留：独立导出正控完成；同AC坏源a2 FAIL保留|
|todo/F-07-AC-05/a2|独立JSON遇null/混合坏条不能输出删减数据还提示复制成功；原本地数据不改|③本轮新测差额：R15-025-T03；原TC 025|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前FAIL：B025-a4-todo-export-mixed：原生隐私自然success后真实copy捕获只剩合法条、toast成功；todo-002|v1.9参数包已消费；未列旧贡献/缺口保留：a2无payload不追认；纯null独立出口和合法3条仍补测，既有FAIL不抹除|
|expiry/F-07-AC-04/a3|ledger坏金额/日期拒导出后同页原导出按钮可再触发真实新读；源恢复合法后再点导出得到完整备份，无自动覆写|③本轮新测差额：R15-025-L01、R15-025-L02；原TC 025|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前FAIL：E1 a2 amount/date两组原按钮三次：初拒/再点/同id源修正后仍0动作新读/clipboard0；cold同合法源完整导出|v1.9参数包已消费；未列旧贡献/缺口保留：expiry001确认；不要求独立retry控件，不以hasRetry=false追认缺陷|
|ledger/F-01-AC-09/a2|不可解析日期账可在日期未知组找到并经编辑修正；同id恢复合法日期后当前月/历史月聚合正确，不丢合法旁记录|③本轮新测差额：R15-043-L01、R15-043-L02；原TC 043|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前BLOCKED：A017-a2原件及ledger-002已证明未知日期/校正入口缺失；043修正链尚未执行|v1.9参数包已消费；未列旧贡献/缺口保留：只阻塞坏日期真实修正链；合法账编辑已由E1完成，不继承整TC FAIL|
|ledger/F-02-AC-11/a2|编辑首写失败留字段与来源，原账/旁记录/偏好不改；下一无关合法设置写及冷读不提交失败编辑，真实重试只更新原id|③本轮新测差额：R15-043-L01；原TC 043|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前PASS：E1 043 current/history首编辑fail原账/prefs exact→真DND第二写→cold原账exact→retry仅改目标|v1.9参数包已消费；未列旧贡献/缺口保留：合法编辑事务满足；坏日期修正另AC09/a2 BLOCKED|
|ledger/F-02-AC-13/a1|语音账改金额保存保id/source/rawText/createdAt、edited=true，回同id详情与原列表并显示已修改|③本轮新测差额：R15-043-L01；原TC 043|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前PASS：E1 043两来源23456分/今天/交通保存保id/source/rawText/createdAt且edited=true，旁exact；E1V043已修改PASS|v1.9参数包已消费；未列旧贡献/缺口保留：分类显示按categoryId正确；夹具旧辅助categoryName不作产品FAIL|
|ledger/F-02-AC-20/a1|当前月与历史月/分类来源编辑取消回原详情不改账，保存回同id详情，返回恢复原筛选并重算，筛选变空仍有出口|③本轮新测差额：R15-043-L01、R15-043-L02；原TC 043|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前PASS：E1 043 current/history餐饮来源cancel原账exact，保存同id详情后返原月/筛选，历史月移出为空；E1V043-history PASS|v1.9参数包已消费；未列旧贡献/缺口保留：合法来源贡献完成；不代表未知日期校正入口已修|
|todo/F-01-AC-01/a1|空列表手填无日期保存后表单关闭、今天没定日期段出现唯一新条；按同源第84行扩非空列表新增，自动归属tab并定位新id、旁记录保全|③本轮新测差额：R15-003-T02；TC 003（v1.7新增源映射）|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|①todo F01:84/124；段一003总览非空失败不冒充空态结果；本行无历史PASS/FAIL|新增list-save/empty-save两成员均必需；不重复总览已知FAIL；源AC新增1、断言新增1，TC不增|
|todo/F-01-AC-15/a1|总览填后取消、列表再入取消、总览再入均明确继续同一会话草稿、回来源tab/原滚动、不新增；按第84–85行核空态手填取消返回并恢复同稿|③本轮新测差额：R15-028-T01；TC 028（v1.7新增源映射）|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|①todo F01:84–85/138；原project A17四快捷历史仅供原贡献，不代签新增全路径|cross-source-cancel/empty-cancel成员均必需；真实控件与来源状态证据，焦点/跨会话无新增承诺|
|todo/F-01-AC-17/a1|独立新草稿A与未完成B隔离；改标题取消不改B，改期保存仅改B且保出身字段，回详情/新tab；新增仍恢复A|③本轮新测差额：R15-044-T02；原TC 044|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前BLOCKED：E1 044草稿A/编辑B隔离、标题取消、失败保实际input.value且不重输重试仅B，元字段/旁C保持；v1.7 segment1 failure/second/draft/cold/same-form-check：同会话保稿与冷后B/C保全分支均有效|不要求跨cold恢复会话表单；原cold-then-no-reinput强BLOCKED保历史，真实明日picker/新tab不降级或移除|
|todo/F-01-AC-20/a1|新建及编辑保存失败保输入无成功，重试唯一/原id；编辑对象消失给提示与可操作列表，不偷偷新建|③本轮新测差额：R15-010-T01、R15-010-T02、R15-044-T02；原TC 010、044|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前PASS：A/E2 010新增失败保值且合法解除唯一；E1 044真实input最新值、无重输重试；目标消失不重建且回列表，E1V044两判PASS；v1.7：segment1/010 failed/input-supp/second-write-boundary/cold/retry，公开返回读允许，无测试侧load/seed；044同页retry/vanished/exit另有效|原强no-intermediate-read/冷后不重输附加要求撤销并保历史；不签无读缓存或冷后草稿。待独立视觉/未跑模块贡献，完整AC不由局部PASS核销|
|todo/F-01-AC-20/a2|null+合法待办时编辑合法B不得把null静默丢弃落盘；首次写失败/第二合法写均保原文，恢复合法源后只改B|③本轮新测差额：R15-044-T01；原TC 044|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前FAIL：E1 044-mixed-confirmation首编辑fail原文exact，真实完成C第二写删除null/cold缺；Bexact/C仅done与doneAt改；合法源恢复只改B；v1.7 segment1 refused/retry/C-check/cold-check：编辑拒写，修源同页仅B，另预开列表C拒写及cold三项exact|真实可达两个成员满足本轮拒写/恢复判据；原连续edit→C强BLOCKED保历史，不冒称同一链或坏源hit0回滚。合法首fail另010/044-T02及段2|
| expiry/F-03-AC-03/a1 | 首页筛选与提醒中心来源编辑取消/保存先回同id详情，再返回原来源/筛选/滚动并重算 | 本轮未选保留；原TC 045 | 本轮未选；修前PASS | ③修前事实，未作当前有效性批准；E1 045 home/alerts取消返同详情/来源；context-checks自定义分类+12旁条，真保存回同page/scroll250→250，旁exact | 周期义务不删除；未选/扩测触发见selection；实际来源/滚动完整；无坏污染替代规范样本 |
| expiry/F-03-AC-03/a2 | 物品编辑写失败保全部输入/原id/来源，偏好影子键不改；下一无关合法写不提交失败编辑，重试仅改目标 | 本轮未选保留；原TC 045 | 本轮未选；修前PASS | ③修前事实，未作当前有效性批准；E1 045两来源首写fail输入/原库/prefs保留→阈值第二写/cold exact→真retry只改同id | 周期义务不删除；未选/扩测触发见selection；mixed读保护无目标入口、下一设置写保null；授权去测试null后编辑为合法恢复，不称坏源下编辑 |
| expiry/F-03-AC-06/a1 | 日期无效物品详情显示日期无效及编辑补全入口，无虚构倒计时/详情恢复提醒；真实修正后同id数据正确 | 本轮未选保留；原TC 045 | 本轮未选；修前PASS | ③修前事实，未作当前有效性批准；E1 norm-invalid合法全日期空，详情日期无效/横杠/编辑修正，真实自绘日历11-23→同id3天→来源/overview/cold，Bexact；E1V045三规范判据PASS | 周期义务不删除；未选/扩测触发见selection；PRD563–577/652–660区分信息不足与污染bad；NaN辅助观察保留，expiry002仅预留，不作为AC06 FAIL |
| expiry/F-03-AC-04/a1 | 两来源物品删除取消/失败留详情原数据/上下文，无已删除提示；失败后第二合法写与冷读仍保目标/旁记录/偏好 | 本轮未选保留；原TC 046 | 本轮未选；修前BLOCKED | ③修前事实，未作当前有效性批准；E1 046 home/alerts/last受控cancel exact、首delete fail→阈值第二写/cold保目标/旁/prefs；mixed读保护及合法解除同id删除已证 | 周期义务不删除；未选/扩测触发见selection；实际原生取消/确认仍缺；不以受控链签原生 |
| expiry/F-03-AC-05/a1 | 物品删除成功仅删目标并回原列表/提醒中心；筛选/角标重算，删末条有真实空态和继续入口 | 本轮未选保留；原TC 046 | 本轮未选；修前BLOCKED | ③修前事实，未作当前有效性批准；E1 046只删A回home食品/alerts，旁Bexact；末条筛选空态/加号E1V046 PASS，真回overview/cold | 周期义务不删除；未选/扩测触发见selection；原生确认缺；加号可见不冒称点过新增，原要求可继续出口满足其可见边界 |
|project/F-01-A30/a4|扩测编辑/删除之后返回总览，同id及旁记录聚合与当前库一致，不残留失败编辑或删除；来源筛选/单位保持|③本轮新测差额：R15-044-T01、R15-043-L01、R15-048-W01；原TC 043、044、045、046、048|BLOCKED（v1.9相关参数包仍有前置或证据缺口）|v1.6执行前登记；③修前BLOCKED：E1 043/044/045/046/048真实overview及同对象新读；E2-031适用卡独算补证；来源筛选/单位按各check保留|v1.9相关参数包仍有BLOCKED；未列旧贡献/缺口保留：043坏日期修正、044改期、046/048原生确认未解；合法现算不代数据保全FAIL|
|expiry/F-06-AC-01/a1|提醒开时铃铛=全局未ack且未handled队列；统计全部=队列+A；换分类不改全局，先别提醒一件角标/队列-1但全部统计不变|③本轮新测差额：R15-047-E06、R15-047-E07；原TC 047|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前PASS：E1 047全部/食品/药品/空类统计3/2/1/0，global badge2；真实ack队列/角标减1而全部统计不变|v1.9参数包已消费；未列旧贡献/缺口保留：按原物品状态含合法invalid/handled边界，非只看截图|
|expiry/F-06-AC-01/a2|先别提醒/恢复/全部停止分别首次写失败：ackAt/handledAt/列表/角标/偏好回原值，只有失败提示；第二合法写不潜伏，原动作重试才提交且不删物品|③本轮新测差额：R15-047-E07；原TC 047|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前PASS：E1 047 ack/restore/all各首fail原items/prefs exact→阈值第二写/cold exact→真动作重试只改ack，未删旁物品|v1.9参数包已消费；未列旧贡献/缺口保留：全部停止为行内动作，无原生确认，不新增native门槛|
|expiry/F-06-AC-04/a1|关闭提醒总开关角标0与已关闭空态，统计仍有临期/过期；真实onShow记录档位，重新开启不补发历史提示；切换写失败回滚|③本轮新测差额：R15-047-E08；原TC 047|FAIL（v1.9相关参数包出现实际失败）|v1.6执行前登记；③修前PASS：E1 047 notify fail回滚；off badge0/统计3/notifyOff，关闭期真home扫描档位再开不补历史提示；E1V047-off PASS；segment2/E08-notify-a2-attribute-check及stable-control：attribute="false"/property=false、raw/data=true，293910ms后同page fresh两查仍false；原阈值第二写/cold与off/re-enable正证保留|expiry005 open，首次引入时点未定；原控件即时retry由E09新增源条款另测；可见像素待判不抵销真实控件值FAIL|
|expiry/F-06-AC-05/a1|提醒中心滚动→详情→返回保持分区/滚动；编辑或提醒操作后依当前数据重算角标与队列|③本轮新测差额：R15-047-E06；原TC 047|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前PASS：E1 047-scroll-check 15条/5停止，scroll800→详情→原page800；恢复仅目标，停止5→4|v1.9参数包已消费；未列旧贡献/缺口保留：滚动/行内重算已补，不沿早期scroll0检查点|
|expiry/F-06-AC-06/a1|全已停止提醒时明确当前无待处理及停止数量，不称所有物品有效；恢复后数量/出口一致|③本轮新测差额：R15-047-E07；原TC 047|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前PASS：E1 047全停显示3件已停止可恢复、不宣称全部有效，E1V047-stopped PASS；真实恢复数量一致|v1.9参数包已消费；未列旧贡献/缺口保留：当前停止原因与出口满足|
|expiry/F-06-AC-07/a1|已停止物品详情无恢复提醒入口；仅提醒中心对应行恢复且不改其他物品|③本轮新测差额：R15-047-E07；原TC 047|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前PASS：E1 047已停止详情完整controls无恢复按钮，提醒中心对应行可恢复且其他对象exact|v1.9参数包已消费；未列旧贡献/缺口保留：实际入口限制已证，不从页面显示反推其他动作|
|expiry/F-06-AC-01/a3|真实首页onShow触发提醒内部写失败后不得潜伏改变alerted/ackAt/handledAt；下一合法设置写与冷读保业务对象，解除后真实重入只按规则更新|③本轮新测差额：R15-047-E01、R15-047-E02、R15-047-E03、R15-047-E04、R15-047-E05、R15-047-E06；原TC 047|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前FAIL：E1 TC047-internal-confirmation scan/finals各首故障1，磁盘旧值；第二阈值写带入A.alerted/C.handledAt，coldEqualsSecond=true|v1.9参数包已消费；未列旧贡献/缺口保留：expiry003 P1；手动ack/restore/all成功不抵销内部失败潜伏；坏null scan hit0另保BLOCKED|
|weight/F-06-AC-15/a1|分组末条/全库末条删除取消或失败留详情及同id克值/来源；下一合法设置写与冷读不潜伏删除，目标设置保持|③本轮新测差额：R15-048-W01；原TC 048|BLOCKED（v1.9相关参数包仍有前置或证据缺口）|v1.6执行前登记；③修前BLOCKED：E1 048 home/list/last/mixed坏G旁条受控cancel、首fail→unitjin第二写/cold精确保克值/来源/目标|v1.9相关参数包仍有BLOCKED；未列旧贡献/缺口保留：仅原生确认仍缺；坏G旁条实际保留，不把首页显示weight005等同存储删除|
|weight/F-06-AC-15/a2|删除成功回来源相邻行/相邻组或真空态，仍可记一笔；首页/趋势重算，无0体重/伪进度，已存目标仍可管理|③本轮新测差额：R15-048-W01；原TC 048|BLOCKED（v1.9相关参数包仍有前置或证据缺口）|v1.6执行前登记；③修前BLOCKED：E1 048仅删A回136斤首页/相邻昨天组/真空态，E1V048三判PASS；空库真点记一笔取消、目标60000保留且可改59000/清除|v1.9相关参数包仍有BLOCKED；未列旧贡献/缺口保留：真实原生确认缺；空库无趋势入口，不深链造空趋势；可达首页/列表/目标终态已证|

## v1.3新增断言与主去向（2行，0新TC）

C探索之后正式纳入，未宣称事前已有正式TC。依据weight F02-B8:66“可选/最多50字/超出截断并提示”、AC19:157“输入60字应停在50字并提示”，并据B11新增/编辑共用表单做一个编辑边界；主PRD≤50与实现拒存不能改写截断预期。探索原件归③本周期实测，既非②采信也非③历史采信。TC029沿原P1/高风险/必需；049仅预留未使用，不纳分母。

| AC/必需断言 | 独立可观察预期 | 唯一主去向/TC | ③当前事实 | 验收证据来源/有效性 | AC断言满足/下一步 |
|weight/F-02-AC-19/a1|新增备注50字可接受；输入51/60字停在50字并提示，不改变数值/单位/日期；同表单编辑也遵守上限|③本轮新测差额：R15-029-W03、R15-029-W04、R15-029-W05、R15-029-W06；原TC 029|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前FAIL：C探索50可保存，51/60完整保留而禁存；E1编辑60同样未截断，50实际保存正控另a2|v1.9参数包已消费；未列旧贡献/缺口保留：weight004；截断预期不被拒存倒推，零异常落库正证保留|
|weight/F-02-AC-19/a2|用户将备注删空或改至50字后清除长度错误并可保存；新增唯一且冷读备注同值；编辑保存仅改同id备注并保其他字段，取消零提交|③本轮新测差额：R15-029-W03、R15-029-W06；原TC 029|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前PASS：E1 TC029-checks：50字唯一67500g/cold、60用户删空后唯一/cold；同id60取消exact、改不同50“新”保存仅note/edited变，旁/元字段exact|v1.9参数包已消费；未列旧贡献/缺口保留：本行恢复完成；原AC19/a1及saving禁用FAIL继续|

## v1.4最小源义务增量（4行、2源AC、0TC）

现有project A29/a1/a3仅能核总览及已列坏源保护，不能把总览正确错误卡当作体重首页证明；weight005补源F01-AC14（异常与边界:99、AC:118），只接009/017既有读取/恢复样本，F01-B2/AC12数值规则作为辅助解释，不因此选择全首页或新增TC。expiry004补F05-AC04/DoD57（设置:30/64；PRD:1319/1740），沿024既定统计边界正式展开。全部为③本周期原run证据，非②采信或③旧周期引用；049未使用。原134行ID/预期/TC去向保持。

| AC/必需断言 | 独立可观察预期 | 唯一主去向/TC | ③当前事实 | 验收证据来源/有效性 | AC断言满足/下一步 |
|weight/F-01-AC-14/a1|体重首页存储读取失败或混合源含不可计算体重时显示错误与可操作重试，不伪空/正常null数值；原文保持，解除故障后重试新读恢复|③本轮新测差额：R15-017-W01、R15-017-W02、R15-009-W01；原TC 009、017|PASS（本轮262文件构建）|v1.6执行前E2/198构建曾FAIL：badG+合法67500g时显示null斤；本轮262构建同构场景复测W01/W02，均error=true、保留原始记录与旁条、其他卡可用且零写；W01独立视觉确认错误态与重试按钮。R15-009-W01另证明同页IO失败→真实retry→main新读130斤/-5斤，独立视觉PASS|当前源AC满足，weight-005对应旧198构建的历史FAIL保留，当前③状态regressed；②已闭环，整链状态见验收报告。段3各行证据见results与visual3-02索引|
|expiry/F-05-AC-04/a1|使用数据真实关闭写成功后仍发送恰一次analytics_toggle，状态维持关闭且以后普通事件停发；合法与坏物品并存均不得吞掉关闭事件|③本轮新测差额：R15-024-T01、R15-024-T03、R15-024-T04；原TC 024|FAIL（v1.9相关参数包出现实际失败）|v1.6执行前登记；③修前FAIL：B024成功off与清理交错有事件；E2 mixed-isolated无维护、raw true→false/recordsExact却事件0，合法正控1；TC024-final关闭后真阈值7→15事件0、cold维持false；新segment2/T03-fail-check、success-check均oneToggle=false，after-boundary证明关闭commit成功/event0；原T01/T02同通道正控|expiry004 reopened；DATA-FIX02③有效失败1次，不按两个成员拆计；原交错影响已齐，待新修复基线回归，不重跑事件0|
|expiry/F-05-AC-04/a2|关闭统计的首次持久化写失败时不发analytics_toggle，原analytics仍true且控件恢复开启/失败提示；解除故障后由真实重试才允许提交|③本轮新测差额：R15-024-T02；原TC 024|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前PASS：TC024-final-failure-check及failed-boundary：first-off-fail阶段定向故障1，raw/UI checked=true、samePage/K6Exact、保存失败toast、event0；解除后同页真重试成功；segment2/T02-fail/held/toggle/ordinary/cold-check：fail1/raw exact/checkedTrue/event0及同页retry均P；旧截图未含目标提示|段3原包failure-visible-supp仅一次合法首fail即时取提示图；旧hold/retry/第二写/cold不重跑，错过取图保BLOCKED|
|expiry/F-05-AC-04/a3|合法关闭的analytics_toggle发生于该次写成功之后；enabled为字符型false，公共上下文含session_id与device_id，不含item_count、物品内容或密钥；不临时翻回analytics来上报|③本轮新测差额：R15-024-T01、R15-024-T02；原TC 024|PASS（v1.9参数包已消费；仅覆盖本行所列边界）|v1.6执行前登记；③修前PASS：TC024-final-retry-success-boundary：hold rawtrue/event0；成功回调enter15/exit17均rawfalse→event19唯一；payload仅session_id、合成device_id、enabled字符串false；success/cold-check旁记录与K6精确|v1.9参数包已消费；未列旧贡献/缺口保留：完整源expiry PRD1319/1393/1395/DoD57允许且要求session_id；无item_count/内容/key，普通阈值15事件0、cold关闭；v1.4缩窄文字已更正，无新业务FAIL|

## v1.8真实PRD源义务增量（1行、0新增AC编号、0TC）

| 源条款/必需断言 | 独立可观察预期 | 唯一主去向/TC | ③当前事实 | 验收证据来源/有效性 | 断言满足/下一步 |
|---|---|---|---|---|---|
|expiry/PRD-6.5-写盘失败/a1|notify/dnd/continuousMode写失败仅报失败，实际控件与落盘原值一致、旁数据保持；同一未重渲染控件再点一次完成原意图而非反向撤销，后续正常写与cold保持已确定状态|③本轮新测差额：R15-047-E09；TC 047（v1.8新增源条款映射）|FAIL（v1.9相关参数包出现实际失败）|①expiry PRD§6.5:680与F05:21/23/29；E08已确认notify回滚FAIL仅交叉线索，不冒充E09已执行|三成员notify-retry/dnd-retry/continuous-retry各完整；T02独立analytics正控不代同setFlag消费者；真实PRD源项1，不伪造AC|

## ②采信与③历史证据（独立计数）

②采信候选 **0条断言/0个AC**；批准0。当前48TC全部选中且必需，故不能同时放入采信候选。开发A1/A2/A3/B记录和recheck-4-testing仅提供风险、失败边界、原编号线索；工程1002/1002不构成功能证据。尚未逐条回原run核全套版本/断言双向映射，因此不批准任何历史PASS。以后若新增未选低风险断言，必须先核原件且证明当前无影响，记录审批人/日期；不能减去本轮P0/P1。

v1.5时点③历史有效证据 **0条断言/0个AC**；旧104AC及旧PASS只保留为真实来源的历史事实。本轮源码/存储/清空共享依赖改变，未有无影响审核支持引用；不得将旧③标为②采信。

来源审查记录：②`reviews/DEV-review-20261117-01/recheck-4-testing.md` 已定向读取；它指出原TC016-R4-02/03/04在settings只读取旧表单对象，未回栈顶；本轮018要求真实返回新读。原05c仅undo=null，未触发清后旧引用；本轮019保留必测。原06b无key无请求；本轮041保留BLOCKED。以上映射是**缺口追溯，不是采信候选**；不产生②采信计数。

## 源验收项汇总（v1.9 TEST15终核）

v1.5的15满足/20不满足/56待验证/2N/A仅为历史快照，原样保存在before。当前按全部必需断言及本轮证据核销：95编号AC+1PRD条款共96项，**4不满足/89待验证/1满足/2工程N/A**。不把局部断言PASS扩大至缺失的其他必需断言。

|AC-ID|原必需断言数|当前主去向数（新/候选/未选/NA）|当前结论|v1.5历史结论/下一步|
|---|---:|---|---|---|
|expiry/PRD-6.5-写盘失败|1|1/0/0/0|不满足|v1.8新增真实PRD源条款；E09 notify/dnd/continuous 三消费者首写失败后的即时重试均未完成原意图，三成员均FAIL；不计作编号AC|
|expiry/F-01-AC-03|2|0/0/2/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|expiry/F-03-AC-03|2|0/0/2/0|待验证|满足；按逐行差额/候选审核/原缺口续核|
|expiry/F-03-AC-04|1|0/0/1/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|expiry/F-03-AC-05|1|0/0/1/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|expiry/F-03-AC-06|1|0/0/1/0|待验证|满足；按逐行差额/候选审核/原缺口续核|
|expiry/F-04-AC-01|2|0/2/0/0|待验证|满足；按逐行差额/候选审核/原缺口续核|
|expiry/F-04-AC-03|3|0/3/0/0|待验证|满足；按逐行差额/候选审核/原缺口续核|
|expiry/F-05-AC-04|3|3/0/0/0|不满足（段2确认FAIL）|不满足；按逐行差额/候选审核/原缺口续核|
|expiry/F-05-AC-11|2|1/0/1/0|待验证|不满足；按逐行差额/候选审核/原缺口续核|
|expiry/F-05-AC-12|2|1/0/1/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|expiry/F-06-AC-01|3|3/0/0/0|待验证|不满足；按逐行差额/候选审核/原缺口续核|
|expiry/F-06-AC-04|1|1/0/0/0|不满足（段2确认FAIL）|待验证；按逐行差额/候选审核/原缺口续核|
|expiry/F-06-AC-05|1|1/0/0/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|expiry/F-06-AC-06|1|1/0/0/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|expiry/F-06-AC-07|1|1/0/0/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|expiry/F-07-AC-04|3|3/0/0/0|待验证|不满足；按逐行差额/候选审核/原缺口续核|
|expiry/F-07-AC-06|1|0/0/1/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|expiry/F-07-AC-10|1|0/0/1/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|expiry/F-07-AC-12|1|1/0/0/0|待验证|不满足；按逐行差额/候选审核/原缺口续核|
|expiry/F-07-AC-13|1|0/0/1/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|expiry/F-07-AC-14|2|1/0/1/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|kit/F-02-AC-01|1|1/0/0/0|待验证|满足；按逐行差额/候选审核/原缺口续核|
|kit/F-02-AC-02|1|0/0/1/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|kit/F-02-AC-03|1|0/0/1/0|待验证|满足；按逐行差额/候选审核/原缺口续核|
|kit/F-02-AC-04|2|1/0/1/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|kit/F-02-AC-05|1|1/0/0/0|待验证|满足；按逐行差额/候选审核/原缺口续核|
|kit/F-02-AC-06|1|0/0/0/1|有据N/A|有据N/A；按逐行差额/候选审核/原缺口续核|
|kit/F-03-AC-01|1|0/0/1/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|kit/F-03-AC-02|1|0/0/1/0|待验证|满足；按逐行差额/候选审核/原缺口续核|
|kit/F-03-AC-03|1|1/0/0/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|kit/F-03-AC-04|1|1/0/0/0|待验证|不满足；按逐行差额/候选审核/原缺口续核|
|kit/F-03-AC-05|1|1/0/0/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|kit/F-04-AC-01|1|1/0/0/0|待验证|不满足；按逐行差额/候选审核/原缺口续核|
|kit/F-04-AC-02|2|1/0/1/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|kit/F-04-AC-03|2|0/0/2/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|kit/F-04-AC-04|1|0/0/1/0|待验证|满足；按逐行差额/候选审核/原缺口续核|
|kit/F-04-AC-05|1|0/0/0/1|有据N/A|有据N/A；按逐行差额/候选审核/原缺口续核|
|ledger/F-01-AC-09|2|2/0/0/0|待验证|不满足；按逐行差额/候选审核/原缺口续核|
|ledger/F-01-AC-10|3|2/0/1/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|ledger/F-02-AC-10|1|1/0/0/0|待验证|不满足；按逐行差额/候选审核/原缺口续核|
|ledger/F-02-AC-11|2|2/0/0/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|ledger/F-02-AC-12|1|1/0/0/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|ledger/F-02-AC-13|1|1/0/0/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|ledger/F-02-AC-20|1|1/0/0/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|project/F-01-A1|1|0/1/0/0|待验证|满足；按逐行差额/候选审核/原缺口续核|
|project/F-01-A16|1|0/1/0/0|待验证|满足；按逐行差额/候选审核/原缺口续核|
|project/F-01-A17|3|1/0/2/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|project/F-01-A21|3|3/0/0/0|不满足（todo004）|不满足；按逐行差额/候选审核/原缺口续核|
|project/F-01-A25|1|1/0/0/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|project/F-01-A26|1|1/0/0/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|project/F-01-A27|2|2/0/0/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|project/F-01-A29|4|4/0/0/0|待验证|不满足；按逐行差额/候选审核/原缺口续核|
|project/F-01-A30|4|4/0/0/0|待验证|不满足；按逐行差额/候选审核/原缺口续核|
|project/F-01-A35|1|0/0/1/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|todo/F-01-AC-01|1|1/0/0/0|待验证|v1.7新增源义务，003-T02两成员NOT-RUN|
|todo/F-01-AC-15|1|1/0/0/0|待验证|v1.7新增源义务，028-T01两成员NOT-RUN|
|todo/F-01-AC-17|1|1/0/0/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|todo/F-01-AC-20|2|2/0/0/0|待验证|不满足；按逐行差额/候选审核/原缺口续核|
|todo/F-03-AC-01|1|1/0/0/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|todo/F-03-AC-02|1|1/0/0/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|todo/F-03-AC-03|1|1/0/0/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|todo/F-03-AC-04|1|1/0/0/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|todo/F-03-AC-05|1|1/0/0/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|todo/F-03-AC-06|1|1/0/0/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|todo/F-03-AC-07|1|1/0/0/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|todo/F-03-AC-08|1|1/0/0/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|todo/F-03-AC-10|1|0/0/1/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|todo/F-03-AC-11|2|1/0/1/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|todo/F-03-AC-12|2|2/0/0/0|待验证|a1因013-T02双真实页面义务仍BLOCKED；a2坏源拒写/保全PASS。局部PASS不抵销a1缺口，源AC整体待验证|
|todo/F-07-AC-01|1|1/0/0/0|待验证|满足；按逐行差额/候选审核/原缺口续核|
|todo/F-07-AC-02|1|1/0/0/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|todo/F-07-AC-03|2|2/0/0/0|待验证|不满足；按逐行差额/候选审核/原缺口续核|
|todo/F-07-AC-04|1|1/0/0/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|todo/F-07-AC-05|2|2/0/0/0|待验证|不满足；按逐行差额/候选审核/原缺口续核|
|todo/F-07-AC-06|1|1/0/0/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|todo/F-07-AC-07|1|1/0/0/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|todo/F-07-AC-10|4|2/0/2/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|todo/F-07-AC-11|1|1/0/0/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|todo/F-07-AC-14|1|1/0/0/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|weight/F-01-AC-14|1|1/0/0/0|满足|本轮262构建同构复测及独立视觉通过；E2/198失败作为旧基线历史，weight-005当前回归regressed|
|weight/F-02-AC-01|1|1/0/0/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|weight/F-02-AC-03|1|1/0/0/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|weight/F-02-AC-04|1|1/0/0/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|weight/F-02-AC-11|1|0/0/1/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|weight/F-02-AC-15|1|1/0/0/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|weight/F-02-AC-16|1|1/0/0/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|weight/F-02-AC-17|1|1/0/0/0|待验证|不满足；按逐行差额/候选审核/原缺口续核|
|weight/F-02-AC-19|2|2/0/0/0|待验证|不满足；按逐行差额/候选审核/原缺口续核|
|weight/F-02-AC-20|1|1/0/0/0|待验证|满足；按逐行差额/候选审核/原缺口续核|
|weight/F-02-AC-22|2|2/0/0/0|待验证|不满足；按逐行差额/候选审核/原缺口续核|
|weight/F-02-AC-23|2|2/0/0/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|weight/F-03-AC-03|1|0/0/1/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|
|weight/F-03-AC-19|2|0/0/2/0|待验证|满足；按逐行差额/候选审核/原缺口续核|
|weight/F-03-AC-20|1|0/0/1/0|待验证|满足；按逐行差额/候选审核/原缺口续核|
|weight/F-06-AC-15|2|2/0/0/0|待验证|待验证；按逐行差额/候选审核/原缺口续核|

## v1.5修前TC与断言统计（历史，非v1.6新执行事实）

历史检查点：smoke+A+B原42为8/3/17/14；v1.2扩测48门槛3/3/21/21；v1.3为6/5/23/14（P/F/B/NR），[v1.3冻结稿](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/inputs/design-v1.3/coverage.md)保存全部旧事实。当前按所有已选必需参数核：**48TC=14PASS/16FAIL/18BLOCKED/0NOT-RUN/0N/A**；原42当前=13/14/15/0，新增043–048=1/2/3/0。TC024两新增子断言现PASS，原todo003/expiry004 FAIL仍优先；合法补证不是业务修复。004由C同周期a5/a6贡献核销，007/016由E2补齐，045由规范样本与独立视觉核销；没有业务修复基线，不能称修复回归通过。

| 模块责任归属 | 唯一TC集合 | 小计 |
|---|---|---:|
| project | E2E-TC-review-001、E2E-TC-review-017、E2E-TC-review-028、E2E-TC-review-030、E2E-TC-review-031 | 5 |
| ledger | E2E-TC-review-002、E2E-TC-review-012、E2E-TC-review-043 | 3 |
| todo | E2E-TC-review-003、E2E-TC-review-010、E2E-TC-review-013、E2E-TC-review-014、E2E-TC-review-015、E2E-TC-review-019、E2E-TC-review-044 | 7 |
| weight | E2E-TC-review-004、E2E-TC-review-026、E2E-TC-review-027、E2E-TC-review-029、E2E-TC-review-042、E2E-TC-review-048 | 6 |
| kit | E2E-TC-review-005、E2E-TC-review-006、E2E-TC-review-032、E2E-TC-review-033、E2E-TC-review-034、E2E-TC-review-035、E2E-TC-review-036、E2E-TC-review-037、E2E-TC-review-038、E2E-TC-review-039、E2E-TC-review-040 | 11 |
| expiry | E2E-TC-review-007、E2E-TC-review-016、E2E-TC-review-045、E2E-TC-review-046、E2E-TC-review-047 | 5 |
| shared | E2E-TC-review-008、E2E-TC-review-009、E2E-TC-review-011、E2E-TC-review-018、E2E-TC-review-020、E2E-TC-review-021、E2E-TC-review-022、E2E-TC-review-023、E2E-TC-review-024、E2E-TC-review-025、E2E-TC-review-041 | 11 |

- 全选48/48：P0=15/P1=33，必需48，可选/未选0；049未启用。全部高风险义务继续在③选集内。
- 138断言：PASS 67 / FAIL 23 / BLOCKED 46 / NOT-RUN 0 / N/A 2；适用136。F05AC04/a2、a3由本轮TC024-final原件核销；原134行ID/预期/去向不变，全部138行ID及TC去向不变，仅a3按完整源更正session_id上下文。
- 93源AC：满足 15 / 不满足 20 / 待验证 56 / 有据N/A 2。按每行与所映射当前必需TC保守核销，不能用行级部分PASS抵销其他必需FAIL。
- 方法上：46TC有本地业务/故障/静态或控件能力实测；040/041仅前提登记，仍在48分母。跨run组合、重试、探索、视觉复判不新增TC；当前48均有状态不表示全部子断言齐备。
- 探索B=924054ms/21轮、C=600794ms/28变体、D=601701ms/74变体；D有408实际导出捕获，准备/恢复/idle不计。三段均完成；无依据增加E探索时长门槛。
- ②采信=0、③历史有效引用=0；全部136适用行归③本轮，新增映射使用本周期原run事实，非历史采信。15确认BUG（4P1/11P2）仍open；expiry002仅预留污染观察，不计确认缺陷。

## v1.5专业适用性与缺口去向（原事实保留）

1. **045规范invalid**：PRD563–577允许信息不足/计算越界，652–660区分非法日历输入；E1合法全日期空→真实自绘日历11-23→同id/来源/overview/cold+三个独立视觉判据均通过。bad字符串日历NaN为真实但非规范样本观察，原FAIL检查点保留，当前045 PASS；不扩大成所有日期无效都无法修正，也不删除污染反例。
2. **017数字字符串与恢复**：ledger F01:77允许可可靠计算的模块展示，末句明示不替代project总览输入验证；project PRD121/128及契约要求整数amountFen。E2混合1分/12345分/数字字符串历史账模块123.46、总览错误不新增FAIL；不将其当合法总览必须通过的正控。合法历史数值账由E1 043证明。恢复以目标键/同id为准：item同页main1、todo重入todo2；ledger/weight重入main0、cold另正控，旧newReadCount含todo读及loadError=false不再采为恢复通过。
3. **数据保全与因果**：todo003在010/013/014/015/019/024/044的后续正常动作过滤null有落盘/cold证据；失败事务本身的合法目标保护、后继唯一等正证保留。024准入完成先删null，清理失败补偿保持该准入状态，不称清理自身删记录。expiry003仅scan/finals失败内存被下一阈值写带入；手动ack/restore/all保护完整。坏null使内部scan不可达的参数仍BLOCKED，不能用hit0签PASS。
4. **清理终态**：E2 022单mixed×21故障，19补偿保全/2已落盘；023六阶段prepare无持久journal、其余真实journal恢复，原件均保。全清成功cold正常初始化空main/prefs，不要求永远六键不存在；只核旧业务/密钥/草稿不复活。无需增加独立toast外观门槛。
5. **剩余必需边界**：009/011首读前IO/损坏恢复失败注入、逐业务API缺失；011第二启动提示及Q-TR-001；ledger/weight目标同页恢复；003/044日期picker、026原生单位确认、028日期子层、030焦点；002/012/015/018/019/021–024/031/046/048原生确认，036原生去设置；014同业务时钟4999/5000与015/019成功清后旧合法undo；029非空list依weight002及mixed-null编辑入口；047/024坏源内部scan；040设备相册、041真实识别授权/版本化证据。详[E2剩余边界](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/fixtures/round-1-e2/remaining-boundaries.md)及C/D设备清单。工具/入口缺口不降门槛；现有失败需②新基线修复后回原复现及影响集。
6. **最小补证已完成**：TC024/F05AC04/a2、a3与关闭后一次真实普通阈值动作均PASS；不新增分母/视觉门槛。138行现无NOT-RUN，46条BLOCKED及23条FAIL仍需按上述具体去向处理；本席仅交专业覆盖事实，不签最终验收。

## TC024修前最小补测参数卡与完成记录（v1.5历史）

沿原P0/高风险/必需；角色为本机合成测试用户，view=mp-app-settings，IF-project-03/05/07。单一合法源analytics=true/device_id为合成标识，记录K6存在位/类型/原值、页面控件开启态、旁业务对象；故障仅定向本次关闭的首次主库存储写，不注入清理故障。真实设置开关操作，wx边界拦截事件确保零真实外发。

- **a2**：实点关闭→首setStorage失败命中一次→等待明确完成→读取磁盘analytics仍true、真实控件开启/失败提示、reportEvent为0、旁记录exact；解除故障后从同页真实重试关闭，核唯一提交。失败动作是否回滚以磁盘、实际控件和事件共同证明，不拿data.form/旧缓存单独判断。
- **a3**：可复用a2解除后的真实重试或独立同源合法关闭；记录有序write-start/write-success-callback/reportEvent标签，证明事件在成功回调后且仅一次；捕获合成payload字段/类型，enabled为字符串false，公共上下文为session_id及device_id、无item_count/物品内容/key。完整PRD§12:1319/1393/1395同时定义enabled及session_id，不能把设置段的“仅device_id”解释为删掉动作字段或统一会话上下文。连续观察analytics保持false并触发一个原有普通使用事件，确认不再上报；不得临时开关DB来制造事件。
- 恢复按公共协议：等写/回调结束→解除探针→逐键原值恢复→cold exact、无pending/unknown；只回收本次合成数据。两行仅按真实原件定状态；无需重跑clear21矩阵、todo队列或所有关闭组合。

本卡已由E2-20261119-01/TC024-final实际完成：[failure-check](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/fixtures/round-1-e2/TC024-final-failure-check.json)、[success-check](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/fixtures/round-1-e2/TC024-final-success-check.json)、[有序边界原件](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/fixtures/round-1-e2/TC024-final-retry-success-boundary.json)、[cold-check](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/fixtures/round-1-e2/TC024-final-cold-check.json)。首次失败阶段seq7以后无事件，前面seq6为建立开启基线的enabled=true事件，不混计；同页重试hold时0事件，落盘回调15/17在唯一关闭event19之前，回调/事件读取均false。实际payload字段为session_id、device_id（TR19-E2-final-device）、enabled（字符串false）；普通阈值7→15后0事件，cold关闭状态/旁数据一致。

**文字更正与历史**：v1.4 a3“附带上下文仅device_id”漏读expiry PRD1393统一session_id规定，1395只排除item_count。按完整需求更正本稿a3预期与用例；其ID/TC映射不变，不把规范要求的session_id判新FAIL，也不重执行有效样本。[v1.4补证前冻结稿](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/inputs/design-v1.4-before-supplement/coverage.md)保留原文字、65P/23F/46B/2NR/2NA与全部历史。

恢复于2026-11-20 05:28:39.037+08：[analytics-final-supplement-restoration](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/fixtures/round-1-e2/analytics-final-supplement-restoration.json)证K6+extra精确、198源码/index未变、overview单栈、全部probe undefined、pending/unknown为空；[handoff](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/testing/cycles/TEST-review-20261119-01/fixtures/round-1-e2/analytics-final-supplement-handoff.json)05:30:06+08确认控制器0、GUI/CLI释放。仅受控wx.reportEvent出口，无真实外发/后台投递证明。视觉索引imageSha256/responseSha256字段更正由root单独保留旧索引，原图/判定未变，67计数不变。
