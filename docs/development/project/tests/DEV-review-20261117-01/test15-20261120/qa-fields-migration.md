# TEST15-FIELDS-FIX-01 测试变更与预期依据

QA只新增正式 `miniprogram/tests/review-test15-fields.test.js`，未修改既有测试或业务源码。新增18项；相关原正式236项预期未翻转，最终合计254/254 PASS，无skip/cancel/todo。没有以实现现状重定需求。

2026-11-20 AD021勘误：仅更正下述TF11/TF12修前失败归因；原文冻结在 `qa-telemetry-before-fields-migration.md`，逐项映射见 `qa-telemetry-ad021-erratum.md`。正式测试、原TAP、5PASS/13FAIL及修后结果未修改，本次未重跑字段GUI。

## 新增断言依据

| TC | 独立预期依据与正负控制 | 原源码结果→修后 |
|---|---|---|
| TF01/02 | ledger F01-AC09/A29、contract2.2：bad不能作为0或过滤；金额1/12345/999999999可读；可靠字符串模块123.45，严格总览/导出拒绝且原文不写 | 单/mixed错误和排序无效原红，当前绿；严格摘要正控原绿保留 |
| TF03/04 | ledger F01异常规则：not-a-date和2026-02-30底组/月排除、日期空禁存；首fail命中→阈值15第二写→cold两坏日期/旁条exact | 原日期展示红；两失败保全原绿（共享事务前数据段已修），当前均绿 |
| TF05 | contract2.2：编辑在出队重新定位目标；先排队修改元字段/删除，不能覆盖最新元字段或假成功 | metadata/删除竞态原红，当前绿 |
| TF06/09 | ledger F02-AC10、weight F02-AC22来源路由：保存与取消分别判定；overview/home/history/list/stats/edit | ledger原红/weight既有正控原绿，当前绿；原生另验真实返回 |
| TF07/08 | weight F01-AC14/A29、contract2.3：坏最新/上一条多消费者错误；retry主键新读130斤、-5斤；0/1/多与kg/jin；67500/65000数字字符串MA7=66250，严格聚合拒绝 | 两坏位置、数值字符串均原红，当前绿 |
| TF11/12 | weight F02-AC19及失败保全：0/50/51/60汉字→0/50/50/50，51/60反馈；原字段与旁条不变；编辑50/清空同id、失败→无关写→cold | TF11自动before新建/编辑两红均在n=0的handler返回值undefined≠空串处停止，未运行到51/60截断/反馈断言；原截断症状红来自③真实60字输入。TF12自动before独立命中60字稿未进入预期写入（0≠1），不能与TF11混写。修后两类均绿；50/清空既有正控原绿 |
| TF10原生 | weight F02-AC17直接要求控件禁用；真实hold时属性true、二次tap仍1提交，release唯一67500g | 原③失败原件沿qa-intake；本次原生PASS，不另造WXML镜像单测 |

## 修前回归与自身有效性

`qa-fields-before-run.json`记录临时副本地址。复制当前miniprogram（排除node_modules/.git），只覆盖mini-fields-before中的21个源码文件；测试本身不变，前段共享storage保持送验前版本。此方法隔离本次字段修复且不触碰工作区。命令 `node --test miniprogram/tests/review-test15-fields.test.js`；原日志 `qa-fields-before-target.tap`：5PASS/13FAIL。13个失败均为断言错误而非缺模块/缺helper，但**不等于13条都命中原业务症状**：TF11两例在n=0返回值断言提前停止；TF12单列为60字稿未进入预期写入。第一项为原 `amountFen:'bad'` 单条不进入错误态。没有把原始红例计作本轮实现修复失败。

当前目标run2 `qa-fields-target-run2.tap`：18PASS/0FAIL；最终相关集合 `qa-fields-impact.tap`：254PASS/0FAIL。最终一次已有效执行后无源码/测试编辑，未重复运行全工程或mutation。

## QA方法修正，原日志保留

1. `qa-fields-target-run1.tap` 15PASS/3FAIL。总览测试在其异步todo读取/生命周期结束前断言；新增有界ready屏障后再取输出，业务断言不放宽。公斤预期原写kg，但本地化源规则输出“公斤”；独立预期仍为-2.5公斤。删除竞态原在调用保存前已删掉目标，实际命中“已不存在→返回”而非出队检查；改为前序hold→排队删除→调用编辑→release，确实命中出队目标消失，仍断言不导航成功/不重建目标。
2. 原生checkpoint2 run1 `Page.callMethod('finishSettle')`返回`Uncaught this.finishSettle is not a function`，已在真实voice页，尚未确认回填；finally恢复exact并disconnect。原脚本/error/runtime/restoration冻结为 `qa-fields-checkpoint2-run1-*`，日志 `qa-fields-native-checkpoint2.log`。接口0.13.0/SDK3.18.0下改用evaluate取得当前真实页面实例，调用既有finishSettle回调；只供合成识别候选，入口与“确认回填”仍真实tap。run2完整链通过。不是业务实现失败，不升级成真实AI调用。
3. CLI初次误用不存在的`runtime`命令退出1，原stdout/stderr保留；随后依据官方help调用automation_runtime_info/currentPage成功。无写副作用。

本次正式旧测试迁移数0；正式新文件1。QA自修尚待独立审T复核，不能自称已认可。执行链中无源码FAIL，交主理人沿TEST15-FIELDS-FIX-01记本轮QA通过，旧CR/AD次数不重置。
