# 覆盖矩阵：TEST-review-20261119-01（唯一当前稿）

版本 **v1.1**；2026-11-19 Asia/Shanghai；作者③设计席。范围由C-020/D-222指定CR001–015、DQ001及共享依赖core影响；源码198文件快照见[inputs/source-baseline.json](cycles/TEST-review-20261119-01/inputs/source-baseline.json)。范围清单以下逐源列出，不使用上一周期104AC作新分母。

## 源清单与分母

本次源清单 **74个AC**：适用 **A=72**，有据N/A **2**（纯L1/单测组织约束，②工程责任）。共 **97条必需断言行**，其中适用95、N/A 2；每条都有唯一主去向。这里的AC按模块+F+编号去重，A1等保留源编号、不另造REQ。

| 模块 | 源文件（当前基线） | 本次全量AC-ID | 数量 |
|---|---|---|---:|
| project | [F-01-原型优化-暖纸调性与今日总览.md](../requirements/project/requirements/F-01-原型优化-暖纸调性与今日总览.md) | F-01-A1、F-01-A16、F-01-A17、F-01-A21、F-01-A25、F-01-A26、F-01-A27、F-01-A29、F-01-A30、F-01-A35 | 10 |
| expiry | [F-01-首页.md](../requirements/expiry/requirements/F-01-首页.md) | F-01-AC-03 | 1 |
| expiry | [F-04-分类.md](../requirements/expiry/requirements/F-04-分类.md) | F-04-AC-01、F-04-AC-03 | 2 |
| expiry | [F-05-设置.md](../requirements/expiry/requirements/F-05-设置.md) | F-05-AC-11、F-05-AC-12 | 2 |
| expiry | [F-07-数据持久化.md](../requirements/expiry/requirements/F-07-数据持久化.md) | F-07-AC-04、F-07-AC-06、F-07-AC-10、F-07-AC-12、F-07-AC-13、F-07-AC-14 | 6 |
| ledger | [F-01-记账首页与账目列表.md](../requirements/ledger/requirements/F-01-记账首页与账目列表.md) | F-01-AC-09、F-01-AC-10 | 2 |
| ledger | [F-02-手动记一笔.md](../requirements/ledger/requirements/F-02-手动记一笔.md) | F-02-AC-10、F-02-AC-11、F-02-AC-12 | 3 |
| todo | [F-03-完成与撤销.md](../requirements/todo/requirements/F-03-完成与撤销.md) | F-03-AC-01、F-03-AC-02、F-03-AC-03、F-03-AC-04、F-03-AC-05、F-03-AC-06、F-03-AC-07、F-03-AC-08、F-03-AC-10、F-03-AC-11、F-03-AC-12 | 11 |
| todo | [F-07-存储与导出.md](../requirements/todo/requirements/F-07-存储与导出.md) | F-07-AC-01、F-07-AC-03、F-07-AC-04、F-07-AC-06、F-07-AC-07、F-07-AC-10、F-07-AC-11、F-07-AC-14 | 8 |
| weight | [F-02-手动记一次体重.md](../requirements/weight/requirements/F-02-手动记一次体重.md) | F-02-AC-01、F-02-AC-03、F-02-AC-04、F-02-AC-11、F-02-AC-15、F-02-AC-16、F-02-AC-17、F-02-AC-20、F-02-AC-22、F-02-AC-23 | 10 |
| weight | [F-03-语音记一次体重.md](../requirements/weight/requirements/F-03-语音记一次体重.md) | F-03-AC-03、F-03-AC-19、F-03-AC-20 | 3 |
| kit | [F-02-图片处理内核.md](../requirements/kit/requirements/F-02-图片处理内核.md) | F-02-AC-01、F-02-AC-02、F-02-AC-03、F-02-AC-04、F-02-AC-05、F-02-AC-06 | 6 |
| kit | [F-03-图片工具集.md](../requirements/kit/requirements/F-03-图片工具集.md) | F-03-AC-01、F-03-AC-02、F-03-AC-03、F-03-AC-04、F-03-AC-05 | 5 |
| kit | [F-04-拼图工具集.md](../requirements/kit/requirements/F-04-拼图工具集.md) | F-04-AC-01、F-04-AC-02、F-04-AC-03、F-04-AC-04、F-04-AC-05 | 5 |

所有未列入本次清单的全项目旧AC及其历史未完成项仍保存在[上一周期归档](history/TEST-project-20261115-01-final-20261119/coverage.md)及原cycle；它们没有被删除或宣布已满足。本轮是本次开发内容的全周期core验收，不重新接管全项目全部需求。图片族仅F02公共管线、F03受影响导出、F04，二维码/拼豆/其他算法未变更；旧L3扫码/随机源/BMI/订阅/后台隐私条款继续留历史去向，不算本周期PASS。

## 全量AC逐必需断言去向及证据映射

本表合并模板“全量去向”和“断言映射”，避免同一断言出现两份主去向。TC列为必需证据组合，涉及多TC须全部完成；test-cases各条“必需贡献”给出实际子场景，不能把复合AC全文在单TC下当作已覆盖；同TC可关联多个AC，但只计一次TC。v1.1消费smoke、round-1-A的最终更正及独立视觉原件，不覆盖旧attempt。断言行按FAIL优先、明确阻塞次之、普通未跑再后汇总；行内PASS仅表示该断言的必需贡献已有证据，AC还须核所列必需TC全部PASS。BLOCKED/NOT-RUN不等于产品失败。

证据索引（下表短名均相对本cycle，具体attempt见原件）：[S：smoke最终总表](cycles/TEST-review-20261119-01/rounds/smoke/results-mini-20261119-01.md)、[A：round-1-A最终对账](cycles/TEST-review-20261119-01/rounds/round-1/results-mini-a-20261119-01.md)；S-fixture目录为`fixtures/smoke-01/`，A-fixture目录为`fixtures/round-1-a/`。 [SV视觉raw](cycles/TEST-review-20261119-01/rounds/smoke/visual-judge-20261119-01.jsonl)业务8判据PASS，另2条通道自验不计业务；[AV视觉raw](cycles/TEST-review-20261119-01/rounds/round-1/visual-judge-a-20261119-01.jsonl)业务6 PASS/2 FAIL。视觉只核其单一可见判据，数据/行为依对应run；不把视觉行数当TC或AC数。

本轮方法为原工程IDE真实入口/元素操作、同对象存储新读及真实canvas文件测量；受控wx读写故障、平台确认/选图/剪贴板/保存出口逐行披露。实际SDK3.18.0，screen375×812/window721，官方CLI0.3.11与既有automator0.13.0/9420；未证明真机相册/真实识别。A末K6 exact、探针解除与198文件一致见[final-check](cycles/TEST-review-20261119-01/fixtures/round-1-a/final-check.json)，root复核见[after-a-source-index-check](cycles/TEST-review-20261119-01/inputs/after-a-source-index-check.json)。非K6历史键`__qa_toasts__`由root另核归属，本稿不声称全存储无历史测试键。

| AC/必需断言 | 独立可观察预期 | 唯一主去向/TC | ③当前事实 | 验收证据来源/有效性 | AC断言满足/下一步 |
|---|---|---|---|---|---|
| project/F-01-A1/a1 | 冷启动与模块根页返回固定总览；标题可访问，无旧物品TabBar或新增全局设置 | ③本轮新实测：E2E-TC-review-001 | PASS | S/001 attempt2：001-trace、001-final-check、001-restored-cold；冷启/五根页返回/标题与无旧TabBar | 本行满足；TC001 PASS |
| project/F-01-A16/a1 | 四快捷各一次到对应新增，未先去首页/列表，未自动录音，四模块记录均不增加 | ③本轮新实测：E2E-TC-review-001 | PASS | S/001：四快捷真实tap；K6不增，录音start=0/识别0 | 本行满足；TC001 PASS |
| project/F-01-A17/a1 | 四快捷空表/已填未保存取消均回原总览实例及滚动；无业务写入；todo草稿可重开 | ③本轮新实测：E2E-TC-review-028 | NOT-RUN | 本检查点未执行对应必需贡献；②采信/③历史有效引用均0 | 依原TC执行；未跑不记PASS |
| project/F-01-A17/a2 | 日期/单位/识别子层返回先关子层，第二次才取消表单 | ③本轮新实测：E2E-TC-review-026、E2E-TC-review-028 | NOT-RUN | 本检查点未执行对应必需贡献；②采信/③历史有效引用均0 | 依原TC执行；未跑不记PASS |
| project/F-01-A17/a3 | 返回后焦点回对应发起快捷，须控件级可观察证据 | ③本轮新实测：E2E-TC-review-030 | BLOCKED | 本检查点尚无适用实测；原外部/控件前提缺口保留 | 按原TC解除外部/控件证据条件后执行，不从分母移除 |
| project/F-01-A21/a1 | 四新增成功按各模块保存规则返回，总览下次显示已提交数据 | ③本轮新实测：E2E-TC-review-002、E2E-TC-review-003、E2E-TC-review-004、E2E-TC-review-007、E2E-TC-review-031 | FAIL | S/002保存12345分唯一，但回overview；E2E-BUG-ledger-001。S/004与A/007成功贡献PASS；S/003新建日期BLOCKED | 记账落点修复后回归002；003原生日期与031聚合仍待完成，正向不抵销FAIL |
| project/F-01-A21/a2 | 四新增写失败留原表单/内容，无成功提示或虚增，修复故障后只写一条 | ③本轮新实测：E2E-TC-review-010、E2E-TC-review-012、E2E-TC-review-029 | NOT-RUN | A/010-a1、012-a1：todo/ledger/expiry首写失败保稿，解除后各唯一；TC010-save-check、TC012-ledger/item-check | 三模块贡献已有证据；029体重必需贡献未跑，不外推 |
| project/F-01-A25/a1 | 今日10分+20分支出、10000分收入显示¥0.30/¥100.00及3笔；昨天及月筛选不影响 | ③本轮新实测：E2E-TC-review-031 | NOT-RUN | 本检查点未执行对应必需贡献；②采信/③历史有效引用均0 | 依原TC执行；未跑不记PASS |
| project/F-01-A26/a1 | 今日未完成2/逾期1/无日1/未来1/完成今日1显示2与1；完成今日项后1，撤销后2 | ③本轮新实测：E2E-TC-review-003、E2E-TC-review-031 | NOT-RUN | S/003-overview-initial/完成/撤销：今日2→1→2、逾期1 | 003贡献PASS；031其余状态/重新计算未跑 |
| project/F-01-A27/a1 | 按业务date与同日createdAt取最近两条；历史晚补记不冒充最新；0条无0体重，1条无差值 | ③本轮新实测：E2E-TC-review-031 | NOT-RUN | 本检查点未执行对应必需贡献；②采信/③历史有效引用均0 | 依原TC执行；未跑不记PASS |
| project/F-01-A27/a2 | 克先相减再转单位；编辑/删除后更新，单位立即一致 | ③本轮新实测：E2E-TC-review-029、E2E-TC-review-031 | NOT-RUN | 本检查点未执行对应必需贡献；②采信/③历史有效引用均0 | 依原TC执行；未跑不记PASS |
| project/F-01-A29/a1 | 单模块API/集合/记录字段/读取异常时该卡显示读取失败与查看出口，不把坏值显示为0/null；其他卡可用 | ③本轮新实测：E2E-TC-review-009、E2E-TC-review-017 | FAIL | A/017-a2-todo-null-record：todoError=false/0项/还没有待办，raw不变；E2E-BUG-todo-001（Q-TR-002已核销）。其他单源错误卡有正证，AV06 PASS | 修复后回归017；009冷启IO、业务API缺失、Q-TR-001仍缺；不得称已删除原文 |
| project/F-01-A29/a2 | 解除故障后重试/再渲染真实新读并恢复现算，零自动seed/业务写/识别/授权 | ③本轮新实测：E2E-TC-review-009、E2E-TC-review-017 | BLOCKED | A/009-a1四组与a2-ledger：真实retry新读3/零写/零外部恢复；017集合retry与wx API恢复返回PASS；坏记录仅冷换源 | 冷启首读注入/坏记录同页恢复/业务API缺失仍缺；009/017扩测，不能以冷替换代retry |
| project/F-01-A30/a1 | 编辑、删除、完成、取消完成、局部/全清、重置演示后四卡读取当前状态；不覆盖单位/筛选/记录 | ③本轮新实测：E2E-TC-review-015、E2E-TC-review-018、E2E-TC-review-021、E2E-TC-review-029、E2E-TC-review-031 | BLOCKED | A/015-a2-controlled-check：受控确认仅删完成，overviewDue=1 | 真实确认未证；018/021/029/031编辑删除/清理等贡献未跑 |
| project/F-01-A35/a1 | 待办/记账/体重设置进入统一中心对应分组；返回原来源状态，不跳expiry | ③本轮新实测：E2E-TC-review-018、E2E-TC-review-028 | NOT-RUN | 本检查点未执行对应必需贡献；②采信/③历史有效引用均0 | 依原TC执行；未跑不记PASS |
| expiry/F-01-AC-03/a1 | 非法JSON原文先保全且读回一致，成功恢复显示提示/空态，再次启动不重复提示 | ③本轮新实测：E2E-TC-review-011 | BLOCKED | A/011-a1-recovery-check/second-cold/cleanup-check：坏JSON副本exact、空态、下一用户保存清副本；AV04首次提示PASS | 第二次不重复提示未证；备份写失败/读回失败/重置失败缺启动前注入；正常不代签失败保全 |
| expiry/F-01-AC-03/a2 | 合法JSON但items非数组的旧DoD20“保副本并重置”与当前A29/IF-05“模块错误不覆盖”存在基准冲突；原文必须保留，业务终态待主理人确认适用规则 | ③本轮新实测：E2E-TC-review-011 | BLOCKED | A/011-a1-conflict-observation/preservation：items非数组实际重置、原文副本exact；仅记事实 | Q-TR-001仍需主理人处理适用基准；不由实现选择业务终态 |
| expiry/F-04-AC-01/a1 | 分类全列表/每类物品数、默认三类固定在前且不可改名、自定义新建入口与创建时间倒序正确 | ③本轮新实测：E2E-TC-review-007 | PASS | A/007-a1-categories-before/created、final-check；AV01默认三类无编辑控件PASS | 本行满足；007 PASS；a2由016独立证明 |
| expiry/F-04-AC-01/a2 | 自定义重命名可用；PRD§6.4名称1–10字且同名不得产生重复，跨入口竞争也保持唯一 | ③本轮新实测：E2E-TC-review-016 | PASS | A/016-a1-same/different/rename-check与length-check；第二事件在release前；0/1/10/11边界 | 本行满足；11字符实际被maxlength截为10，不宣称接受11字符 |
| expiry/F-04-AC-03/a1 | 来源物品表单的分类弹层取消/遮罩/适用返回均保草稿及原分类，不创建分类 | ③本轮新实测：E2E-TC-review-007 | PASS | A/007-a1-cancel/mask：字段逐值相同、无类别新增；自绘sheet无独立返回控件 | 适用取消/遮罩均满足；不伪造不适用独立返回分支 |
| expiry/F-04-AC-03/a2 | 创建写失败留分类名称可重试，失败没有新增；重试只建一条 | ③本轮新实测：E2E-TC-review-016 | PASS | A/016-a1-create-check/fail-hook-log：首写失败保名称/0新增，真实重试只1条 | 本行满足；受控wx写失败，非设备介质故障 |
| expiry/F-05-AC-11/a1 | 全清确认明示四模块、共享密钥及不可恢复；取消零写且所有已存数据/临时态保留 | ③本轮新实测：E2E-TC-review-021 | NOT-RUN | 本检查点未执行对应必需贡献；②采信/③历史有效引用均0 | 依原TC执行；未跑不记PASS |
| expiry/F-05-AC-11/a2 | 失败保全部模块、密钥、损坏副本、草稿/识别/详情；恢复未完如实阻断，不显示已清空 | ③本轮新实测：E2E-TC-review-022、E2E-TC-review-023、E2E-TC-review-024 | NOT-RUN | 本检查点未执行对应必需贡献；②采信/③历史有效引用均0 | 依原TC执行；未跑不记PASS |
| expiry/F-05-AC-12/a1 | 全清成功留设置完成，四模块为空、仅默认分类、weight默认设置、共享密钥及损坏副本清除 | ③本轮新实测：E2E-TC-review-021 | NOT-RUN | 本检查点未执行对应必需贡献；②采信/③历史有效引用均0 | 依原TC执行；未跑不记PASS |
| expiry/F-05-AC-12/a2 | 成功后旧详情、草稿、识别结果/迟到回调失效，不能复活业务记录 | ③本轮新实测：E2E-TC-review-019、E2E-TC-review-020、E2E-TC-review-021 | NOT-RUN | 本检查点未执行对应必需贡献；②采信/③历史有效引用均0 | 依原TC执行；未跑不记PASS |
| expiry/F-07-AC-04/a1 | App备份为紧凑JSON，既有11键加todo共12键，schema与当前库一致，四模块当前数据完整 | ③本轮新实测：E2E-TC-review-008 | PASS | A/008-a2-export-check：合法数值updatedAt、12紧凑键/schema5、四库逐值一致 | 本行满足；a1不规范fixture的同构误判已撤回；a2有效 |
| expiry/F-07-AC-04/a2 | 读库错误/恢复未完拒绝假空备份，显示可恢复出口 | ③本轮新实测：E2E-TC-review-025 | NOT-RUN | 本检查点未执行对应必需贡献；②采信/③历史有效引用均0 | 依原TC执行；未跑不记PASS |
| expiry/F-07-AC-06/a1 | 有效主库冷启deviceId保持；损坏恢复沿用prefs的旧deviceId，恢复前后相同 | ③本轮新实测：E2E-TC-review-011 | PASS | A/011-a1-valid-check/recovery-check/cleanup-check：有效库冷启及坏JSON沿prefs旧deviceId均相同 | 本行证据满足；关联必需TC011仍BLOCKED，AC暂不核销 |
| expiry/F-07-AC-10/a1 | 全清成功损坏副本不存在；失败时副本原文仍在，不提前丢失 | ③本轮新实测：E2E-TC-review-021、E2E-TC-review-022 | NOT-RUN | 本检查点未执行对应必需贡献；②采信/③历史有效引用均0 | 依原TC执行；未跑不记PASS |
| expiry/F-07-AC-12/a1 | App备份含ledgerEntries与同构todo，不含aiKey/deviceId/defaultTool/内部恢复日志 | ③本轮新实测：E2E-TC-review-008、E2E-TC-review-025 | NOT-RUN | A/008-a2-export-check合法备份含ledger/todo，无key/deviceId/defaultTool；受控剪贴板 | 合法库贡献PASS；025维护/恢复日志及错误备份贡献未跑 |
| expiry/F-07-AC-13/a1 | 全清取消/失败后模块、密钥、草稿、识别结果及详情引用保持，不显示已清空 | ③本轮新实测：E2E-TC-review-021、E2E-TC-review-022、E2E-TC-review-023 | NOT-RUN | 本检查点未执行对应必需贡献；②采信/③历史有效引用均0 | 依原TC执行；未跑不记PASS |
| expiry/F-07-AC-14/a1 | 全清成功真实空态；旧详情/草稿/识别回调不复活；恢复未知期间不得冒称成功 | ③本轮新实测：E2E-TC-review-019、E2E-TC-review-020、E2E-TC-review-021、E2E-TC-review-023 | NOT-RUN | 本检查点未执行对应必需贡献；②采信/③历史有效引用均0 | 依原TC执行；未跑不记PASS |
| ledger/F-01-AC-09/a1 | 读取失败进入/重试显示错误与重试，不伪空态不清数据；解除后能新读恢复 | ③本轮新实测：E2E-TC-review-009、E2E-TC-review-017 | FAIL | A/009真实retry保护PASS；017-a2不可解析日期伪空/金额bad伪0；AV07/08 FAIL；E2E-BUG-ledger-002/003 | 按F01异常表核：日期未知组+校正出口、不可计算金额读取异常；修复及009/017剩余支必测 |
| ledger/F-01-AC-10/a1 | 全库1笔删除取消原账仍在；成功回全空态 | ③本轮新实测：E2E-TC-review-002 | BLOCKED | S/002原生cancel/confirm回执未dismiss，实际仍1笔；早期“确认后空”模板错误已撤回 | 需可靠原生确认路径验证取消/成功，不将002路由FAIL传为删除FAIL |
| ledger/F-01-AC-10/a2 | 删除写失败原账仍在；下一次无关设置成功及冷读仍保同id/金额 | ③本轮新实测：E2E-TC-review-012 | BLOCKED | A/012-a2-delete-controlled-check/failed/second-write/persisted：受控confirm后删除写fail，免打扰成功写及冷读保同id/12345 | 客户端处理贡献PASS；真实原生确认仍缺，TC012不能PASS |
| ledger/F-02-AC-10/a1 | 本月合法新增回本月首页，计数+1且正确日期组可见，排序不乱 | ③本轮新实测：E2E-TC-review-002 | FAIL | S/002-saved与after-save-settled：1条amountFen12345，实际overview单页；E2E-BUG-ledger-001 | 修复后从真实总览快捷复现并核本月首页/同id/排序 |
| ledger/F-02-AC-11/a1 | 保存写失败提示重试、全部字段保留且无新账；解除后重试仅保存一笔 | ③本轮新实测：E2E-TC-review-012 | PASS | A/012-a1-ledger-input/ledger-check/fail-hook-log：失败保金额/分类/日/备注，重试唯一 | 本行证据满足；TC012原生删除仍BLOCKED，AC暂不核销 |
| ledger/F-02-AC-12/a1 | 快速连点保存仅写1条，保存中不可重复提交 | ③本轮新实测：E2E-TC-review-012 | PASS | A/012-a1-double-held/ledger-check/double-hook-log：真实两tap均在首写hold期，只1次写/1条 | 本行证据满足；TC012仍BLOCKED，AC暂不核销 |
| todo/F-03-AC-01/a1 | 完成提交后原段移除、已完成计数+1、撤销条出现；挂起/失败不能形成持久成功 | ③本轮新实测：E2E-TC-review-003、E2E-TC-review-013 | PASS | S/003真实完成移段/计数/撤销条；A/013-a1-success/fail-check：挂起/失败无持久假成功 | 两TC贡献齐备；003整体新建日期BLOCKED，AC暂不核销 |
| todo/F-03-AC-02/a1 | 持久完成后5秒内撤销，同id回原分段、计数还原、撤销条消失 | ③本轮新实测：E2E-TC-review-003、E2E-TC-review-014 | BLOCKED | S/003真实1675ms撤销；A/014-a1-normal-check weekly5秒内撤销均有效 | 014原定4999边界探针未控制业务时钟；保BLOCKED，不以普通<5秒替代 |
| todo/F-03-AC-03/a1 | 超过5秒撤销条消失，任务仍在已完成段，重启不回滚 | ③本轮新实测：E2E-TC-review-014 | PASS | A/014-a2-real-*：真实等待5300ms+操作，条消失、同id仍done且冷读可见 | 本行满足；014精确边界仍BLOCKED，AC暂不核销 |
| todo/F-03-AC-04/a1 | 每周重复任务完成生成一条同名source=repeat后继，并提示已生成下一条 | ③本轮新实测：E2E-TC-review-014 | PASS | A/014-a1-normal-check：weekly仅1同名source=repeat后继due11-26，生成提示 | 本行满足；014整体BLOCKED，AC暂不核销 |
| todo/F-03-AC-05/a1 | 已完成展开取消完成后，按dueISO回未完成段，计数减1 | ③本轮新实测：E2E-TC-review-014 | PASS | A/014真实done行展开取消完成，doneCount1→0，同id按日期回today | 本行满足；014整体BLOCKED，AC暂不核销 |
| todo/F-03-AC-06/a1 | 重复任务5秒内撤销同时移除该次生成的后继，其他记录不变 | ③本轮新实测：E2E-TC-review-014 | PASS | A/014-a1-normal-check：撤A只去当次后继；撤B保A既有后继及其他原条 | 本行满足；014整体BLOCKED，AC暂不核销 |
| todo/F-03-AC-07/a1 | 勾选完成为一步，无确认弹窗 | ③本轮新实测：E2E-TC-review-003 | PASS | S/003真实checkbox一步完成，无确认弹窗 | 本行满足；003新建日期仍BLOCKED，AC暂不核销 |
| todo/F-03-AC-08/a1 | 已完成勾选框操作无效果；长期恢复须走取消完成 | ③本轮新实测：E2E-TC-review-014 | PASS | A/014真实done勾选框tap前后todo原文完全一致；长期恢复走展开取消 | 本行满足；014整体BLOCKED，AC暂不核销 |
| todo/F-03-AC-10/a1 | 当前tab最后一条完成后显示筛选空态及撤销；4999ms可回、5000ms不再快速撤销但可取消完成 | ③本轮新实测：E2E-TC-review-014 | BLOCKED | A/014末项完成空sections+undo，真实>5秒及长期取消PASS；clock4999/5000-check作废 | 需同业务计时域有效时钟；两探针不是产品FAIL，也不能签边界PASS |
| todo/F-03-AC-11/a1 | 连续完成A/B只撤销最新B及其后继，不损A；并发独立页修改均保留 | ③本轮新实测：E2E-TC-review-013、E2E-TC-review-014 | PASS | A/013详情A→既有列表B实际并发及冷读；014连续完成只撤最新B/后继 | 贡献齐备；013等价入口差异已披露；014整体BLOCKED，AC另有a2缺口 |
| todo/F-03-AC-11/a2 | 清除已完成/清空后触发旧撤销，目标及后继均不复活，计数一致 | ③本轮新实测：E2E-TC-review-015、E2E-TC-review-019 | BLOCKED | A/015清前undo存在，清后无可达旧UI；仅undo=null不足以证不复活 | 015真实旧事件缺口；019局部/全清旧撤销未跑，保原必需断言 |
| todo/F-03-AC-12/a1 | 完成/撤销/取消完成分别写失败，原条/后继/计数不变，无假成功，重试可用 | ③本轮新实测：E2E-TC-review-013、E2E-TC-review-014 | PASS | A/013完成首写fail与下一合法写；014-a1-undo/uncomplete-*撤销/取消失败均保原条/后继/计数且可重试 | 三失败变体齐备；014整体BLOCKED，AC暂不核销 |
| todo/F-07-AC-01/a1 | 本机3条时设置待办分组显示3条与导出/清空两动作 | ③本轮新实测：E2E-TC-review-008 | PASS | A/008-a1-entry-groups及AV02：设置本机3条、导出/清空两动作 | 本行满足；008 PASS |
| todo/F-07-AC-03/a1 | App备份todo与存储同构且updatedAt不重写，不含识别密钥 | ③本轮新实测：E2E-TC-review-008 | PASS | A/008-a2-export-check：数字updatedAt1795084800123不改，todo信封deepEqual、合成key缺失 | 本行满足；a1 ISO updatedAt/repeat=none夹具结论撤回，不混用 |
| todo/F-07-AC-04/a1 | 清空待办成功只移除todo；其他三模块数据、草稿、识别密钥保持 | ③本轮新实测：E2E-TC-review-018 | NOT-RUN | 本检查点未执行对应必需贡献；②采信/③历史有效引用均0 | 依原TC执行；未跑不记PASS |
| todo/F-07-AC-06/a1 | 完成一条后重启仍已完成，跨页操作不丢其他合法更新 | ③本轮新实测：E2E-TC-review-003、E2E-TC-review-013 | PASS | S/003-a2-cold-read/done-list；A/013-a1-success/fail-check冷读独立更新均保留 | 贡献齐备；003整体BLOCKED，AC暂不核销 |
| todo/F-07-AC-07/a1 | 新增写失败提示保存失败并保字段，列表无该条，故障解除后可保存 | ③本轮新实测：E2E-TC-review-010 | PASS | A/010-a1-save-check与AV03：失败提示/真实input保稿，无再输入重试仅1条；真缺键新增 | 本行满足；data.form初值不用作真实input证据；010 PASS |
| todo/F-07-AC-10/a1 | 局部清空取消/失败保记录、未存草稿、有效撤销/识别状态；成功失效todo且不伤其他模块/密钥 | ③本轮新实测：E2E-TC-review-018、E2E-TC-review-020 | NOT-RUN | 本检查点未执行对应必需贡献；②采信/③历史有效引用均0 | 依原TC执行；未跑不记PASS |
| todo/F-07-AC-10/a2 | 成功后真实返回各原表单、重开todo空新增；草稿不复活 | ③本轮新实测：E2E-TC-review-018 | NOT-RUN | 本检查点未执行对应必需贡献；②采信/③历史有效引用均0 | 依原TC执行；未跑不记PASS |
| todo/F-07-AC-10/a3 | 清后触发旧撤销与迟到识别，原任务和临时结果不复活 | ③本轮新实测：E2E-TC-review-019、E2E-TC-review-020 | NOT-RUN | 本检查点未执行对应必需贡献；②采信/③历史有效引用均0 | 依原TC执行；未跑不记PASS |
| todo/F-07-AC-11/a1 | 清除已完成确认准确含早于7天的2条；仅删完成，保未完成1及新建草稿A，留合法出口 | ③本轮新实测：E2E-TC-review-015 | BLOCKED | A/015-a1原生prompt 3条含旧2条，AV05 PASS；a2-controlled-check取消全保/确认仅删done并保草稿A | 受控平台confirm/cancel处理有效，真实系统按钮操作未证，不能PASS |
| todo/F-07-AC-14/a1 | 全清成功后待办真实空态，旧草稿、临时识别及撤销引用失效 | ③本轮新实测：E2E-TC-review-019、E2E-TC-review-020、E2E-TC-review-021 | NOT-RUN | 本检查点未执行对应必需贡献；②采信/③历史有效引用均0 | 依原TC执行；未跑不记PASS |
| weight/F-02-AC-01/a1 | 新表数值空、今日、偏好单位，保存禁用；不同会话不残留编辑态 | ③本轮新实测：E2E-TC-review-004、E2E-TC-review-026、E2E-TC-review-029 | NOT-RUN | S/004-fresh-0/1空值/今日/jin/canSave=false贡献PASS | 026往返/029编辑后新建不残留未跑 |
| weight/F-02-AC-03/a1 | 67.5公斤保存后新读weightG=67500，onShow往返不改数值与单位 | ③本轮新实测：E2E-TC-review-004、E2E-TC-review-026、E2E-TC-review-027 | NOT-RUN | S/004-input/saved-0：67.5kg→67500g | 026/027 onShow/意图贡献未跑 |
| weight/F-02-AC-04/a1 | 135斤保存后新读weightG=67500，精确换算且只保存一次 | ③本轮新实测：E2E-TC-review-004、E2E-TC-review-026 | NOT-RUN | S/004-input/saved-1：135jin→67500g且唯一 | 026单位往返贡献未跑 |
| weight/F-02-AC-11/a1 | 135斤改公斤弹二次确认并说明135将表示135公斤；取消数值/单位均保留 | ③本轮新实测：E2E-TC-review-026 | NOT-RUN | 本检查点未执行对应必需贡献；②采信/③历史有效引用均0 | 依原TC执行；未跑不记PASS |
| weight/F-02-AC-15/a1 | 首页来源保存回首页，新记录可见计数+1；历史补记不冒充今日 | ③本轮新实测：E2E-TC-review-004、E2E-TC-review-031 | NOT-RUN | S/004两次回weight/index，新记录可见count1→2 | 031历史补记贡献未跑 |
| weight/F-02-AC-16/a1 | 落盘失败留全部已填内容和来源，提示重试；再次保存仅1条 | ③本轮新实测：E2E-TC-review-029 | NOT-RUN | 本检查点未执行对应必需贡献；②采信/③历史有效引用均0 | 依原TC执行；未跑不记PASS |
| weight/F-02-AC-17/a1 | 连点保存仅1条，保存中禁用 | ③本轮新实测：E2E-TC-review-029 | NOT-RUN | 本检查点未执行对应必需贡献；②采信/③历史有效引用均0 | 依原TC执行；未跑不记PASS |
| weight/F-02-AC-20/a1 | 375×812视口保存按钮可见；无需先滚动即可点击合法保存 | ③本轮新实测：E2E-TC-review-042 | NOT-RUN | 本检查点未执行对应必需贡献；②采信/③历史有效引用均0 | 依原TC执行；未跑不记PASS |
| weight/F-02-AC-22/a1 | 列表滚动→新增→语音辅助返回同表单保输入，取消回来源；再新增为空/今日/偏好单位 | ③本轮新实测：E2E-TC-review-028 | NOT-RUN | 本检查点未执行对应必需贡献；②采信/③历史有效引用均0 | 依原TC执行；未跑不记PASS |
| weight/F-02-AC-22/a2 | 列表来源保存定位新记录；总览来源保存按规则回体重首页 | ③本轮新实测：E2E-TC-review-029 | NOT-RUN | 本检查点未执行对应必需贡献；②采信/③历史有效引用均0 | 依原TC执行；未跑不记PASS |
| weight/F-02-AC-23/a1 | 语音记录编辑取消零提交；再编辑保存只改该id，source/rawText/createdAt保留且edited=true | ③本轮新实测：E2E-TC-review-029 | NOT-RUN | 本检查点未执行对应必需贡献；②采信/③历史有效引用均0 | 依原TC执行；未跑不记PASS |
| weight/F-02-AC-23/a2 | 编辑后按新日期定位，详情按来源返回；新建不残留编辑 | ③本轮新实测：E2E-TC-review-029 | NOT-RUN | 本检查点未执行对应必需贡献；②采信/③历史有效引用均0 | 依原TC执行；未跑不记PASS |
| weight/F-03-AC-03/a1 | 无key语音入口灰态并标需密钥；点击不申请麦克风、不发识别请求 | ③本轮新实测：E2E-TC-review-026 | NOT-RUN | 本检查点未执行对应必需贡献；②采信/③历史有效引用均0 | 依原TC执行；未跑不记PASS |
| weight/F-03-AC-19/a1 | 已有135斤、手选昨天及备注，确认67.5公斤/今天/另备注候选后整组原值保留；未触碰空字段可补 | ③本轮新实测：E2E-TC-review-027 | NOT-RUN | 本检查点未执行对应必需贡献；②采信/③历史有效引用均0 | 依原TC执行；未跑不记PASS |
| weight/F-03-AC-19/a2 | 显式点当前单位、手动删空备注、显式选今天均保意图；取消选择不产生意图；保存失败/重试/onShow不解除保护 | ③本轮新实测：E2E-TC-review-027 | NOT-RUN | 本检查点未执行对应必需贡献；②采信/③历史有效引用均0 | 依原TC执行；未跑不记PASS |
| weight/F-03-AC-20/a1 | 取消识别/另开会话/清空后旧回调无效不复活；直接保存失败留候选与来源，数据不增，重试只1条 | ③本轮新实测：E2E-TC-review-020、E2E-TC-review-027 | NOT-RUN | 本检查点未执行对应必需贡献；②采信/③历史有效引用均0 | 依原TC执行；未跑不记PASS |
| kit/F-02-AC-01/a1 | 压缩/拼图及共用图片链路源码零wx.request/uploadFile/识别调用；运行不触发这些网络动作 | ③本轮新实测：E2E-TC-review-038 | NOT-RUN | 本检查点未执行对应必需贡献；②采信/③历史有效引用均0 | 依原TC执行；未跑不记PASS |
| kit/F-02-AC-02/a1 | 真实4000×3000图片在当前IDE成功解码处理，有预览和实际文件，不白屏/崩溃 | ③本轮新实测：E2E-TC-review-005 | BLOCKED | S/005受控chooseMedia后真实canvas产物4000×3000/73268bytes，SV005-preview PASS | 本地解码/预览已证；原TC必需真实选择器未证，不能整行/TC核销 |
| kit/F-02-AC-03/a1 | 压不到200KB时显示实测最接近值及建议，不显示已压到200KB；最多5次 | ③本轮新实测：E2E-TC-review-032 | NOT-RUN | 本检查点未执行对应必需贡献；②采信/③历史有效引用均0 | 依原TC执行；未跑不记PASS |
| kit/F-02-AC-04/a1 | 受控权限拒绝显示独立文案+去设置且保预览，系统失败不同；实际点击去设置仅调一次入口 | ③本轮新实测：E2E-TC-review-036 | NOT-RUN | 本检查点未执行对应必需贡献；②采信/③历史有效引用均0 | 依原TC执行；未跑不记PASS |
| kit/F-02-AC-04/a2 | 真实设备拒绝/去设置/再授权后保存，系统权限及实际相册行为符合承诺 | ③本轮新实测：E2E-TC-review-040 | BLOCKED | 本检查点尚无适用实测；原外部/控件前提缺口保留 | 按原TC解除外部/控件证据条件后执行，不从分母移除 |
| kit/F-02-AC-05/a1 | 离页与连续再导出只清理本次临时文件；临时目录新增差额归零，原文件不删 | ③本轮新实测：E2E-TC-review-037 | NOT-RUN | 本检查点未执行对应必需贡献；②采信/③历史有效引用均0 | 依原TC执行；未跑不记PASS |
| kit/F-02-AC-06/a1 | 纯逻辑置L1且裸require/单测覆盖：②工程门禁责任，③功能验收不重跑 | 有据N/A：②工程责任；保留需求 | N/A | N/A：设计师依职责评估，2026-11-19 | 不纳③业务门槛；②负责原工程证据 |
| kit/F-03-AC-01/a1 | 压缩达标/未达标均显示实测值；显示与被测真实产物一致，保存复用同一路径 | ③本轮新实测：E2E-TC-review-005、E2E-TC-review-032、E2E-TC-review-033 | BLOCKED | S/005-generated-read/product-meta/save-boundary：71.6KB/200KB与73268bytes一致，同path；SV005-number PASS | 原生选择器仍缺；032未达标/033路径失效与再导出未跑 |
| kit/F-03-AC-02/a1 | 压不到目标含实测值与下一步建议，不含已压到字样；失败测量不当0KB成功 | ③本轮新实测：E2E-TC-review-032 | NOT-RUN | 本检查点未执行对应必需贡献；②采信/③历史有效引用均0 | 依原TC执行；未跑不记PASS |
| kit/F-03-AC-03/a1 | 透明PNG转JPEG真实产物背景白且无黑边，界面显示填白提示 | ③本轮新实测：E2E-TC-review-039 | NOT-RUN | 本检查点未执行对应必需贡献；②采信/③历史有效引用均0 | 依原TC执行；未跑不记PASS |
| kit/F-03-AC-04/a1 | 水印平铺真实产物有逐行错位，保持预览与导出一致 | ③本轮新实测：E2E-TC-review-039 | NOT-RUN | 本检查点未执行对应必需贡献；②采信/③历史有效引用均0 | 依原TC执行；未跑不记PASS |
| kit/F-03-AC-05/a1 | 压缩/尺寸格式/水印导出均经过共同saveToAlbum出口，实际保存参数与产物一致 | ③本轮新实测：E2E-TC-review-038、E2E-TC-review-039 | NOT-RUN | 本检查点未执行对应必需贡献；②采信/③历史有效引用均0 | 依原TC执行；未跑不记PASS |
| kit/F-04-AC-01/a1 | 3×3切图预览可见1–9行优先序号，真实导出文件顺序/命名对应，比例/余数不变形 | ③本轮新实测：E2E-TC-review-035 | NOT-RUN | 本检查点未执行对应必需贡献；②采信/③历史有效引用均0 | 依原TC执行；未跑不记PASS |
| kit/F-04-AC-02/a1 | 9张第3张受控系统失败仍尝试余下，汇总8成1败并说明原因；全成/全败也准确 | ③本轮新实测：E2E-TC-review-035 | NOT-RUN | 本检查点未执行对应必需贡献；②采信/③历史有效引用均0 | 依原TC执行；未跑不记PASS |
| kit/F-04-AC-02/a2 | 真实系统相册按序落地；真实普通失败/权限拒绝的结果与汇总一致，未尝试量如实 | ③本轮新实测：E2E-TC-review-040 | BLOCKED | 本检查点尚无适用实测；原外部/控件前提缺口保留 | 按原TC解除外部/控件证据条件后执行，不从分母移除 |
| kit/F-04-AC-03/a1 | 3图真实调序/删除后缩略图、预览及实际文件同一顺序/数量；gap0/10/20/40均入产物 | ③本轮新实测：E2E-TC-review-006 | BLOCKED | S/006-summary/pixel-measurements：调序CAB删A为CB，gap0/10/20/40均实物；SV三个CB判据PASS | 受控选图下交互/成品满足；原生选择器必需前置未证，006仍BLOCKED |
| kit/F-04-AC-03/a2 | 各图统一宽等比缩放且四角不裁切；小宽/非方图与宽1000→640保持同一比例 | ③本轮新实测：E2E-TC-review-006、E2E-TC-review-034 | BLOCKED | S/006-wide640-meta：1000×600→640×384；SV原图/成品/预览四角PASS | 006原生选择器缺；034小宽/非方边界未跑 |
| kit/F-04-AC-04/a1 | 20张禁继续添加；总高8000可处理，8001拦截且保存不可用、给分批说明 | ③本轮新实测：E2E-TC-review-034 | NOT-RUN | 本检查点未执行对应必需贡献；②采信/③历史有效引用均0 | 依原TC执行；未跑不记PASS |
| kit/F-04-AC-05/a1 | 等分/统一宽尺寸计算在L1且有含余数单测：②工程门禁责任，③不重跑 | 有据N/A：②工程责任；保留需求 | N/A | N/A：设计师依职责评估，2026-11-19 | 不纳③业务门槛；②负责原工程证据 |
| todo/F-07-AC-10/a4 | 真实服务在途识别于局部清空后不可回填（AD016真实边界）；失败/取消仍保该会话有效性 | ③本轮新实测：E2E-TC-review-041 | BLOCKED | 本检查点尚无适用实测；原外部/控件前提缺口保留 | 按原TC解除外部/控件证据条件后执行，不从分母移除 |
| expiry/F-07-AC-14/a2 | 真实服务迟到结果于全清成功后不可回填四模块（AD016真实边界） | ③本轮新实测：E2E-TC-review-041 | BLOCKED | 本检查点尚无适用实测；原外部/控件前提缺口保留 | 按原TC解除外部/控件证据条件后执行，不从分母移除 |

## ②采信与③历史证据（独立计数）

②采信候选 **0条断言/0个AC**；批准0。当前42TC全部选中且必需，故不能同时放入采信候选。开发A1/A2/A3/B记录和recheck-4-testing仅提供风险、失败边界、原编号线索；工程1002/1002不构成功能证据。尚未逐条回原run核全套版本/断言双向映射，因此不批准任何历史PASS。以后若新增未选低风险断言，必须先核原件且证明当前无影响，记录审批人/日期；不能减去本轮P0/P1。

③历史有效证据 **0条断言/0个AC**；旧104AC及旧PASS只保留为真实来源的历史事实。本轮源码/存储/清空共享依赖改变，未有无影响审核支持引用；不得将旧③标为②采信。

来源审查记录：②`reviews/DEV-review-20261117-01/recheck-4-testing.md` 已定向读取；它指出原TC016-R4-02/03/04在settings只读取旧表单对象，未回栈顶；本轮018要求真实返回新读。原05c仅undo=null，未触发清后旧引用；本轮019保留必测。原06b无key无请求；本轮041保留BLOCKED。以上映射是**缺口追溯，不是采信候选**；不产生②采信计数。

## AC汇总

| AC-ID | 必需断言数 | ③必测通过 | AC结论 | 未完成去向 |
|---|---:|---|---|---|
| expiry/F-01-AC-03 | 2 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-011 |
| expiry/F-04-AC-01 | 2 | 是；断言与必需TC均PASS | 满足 | 已核本轮S/A原件；不外推范围 |
| expiry/F-04-AC-03 | 2 | 是；断言与必需TC均PASS | 满足 | 已核本轮S/A原件；不外推范围 |
| expiry/F-05-AC-11 | 2 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-021、E2E-TC-review-022、E2E-TC-review-023、E2E-TC-review-024 |
| expiry/F-05-AC-12 | 2 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-019、E2E-TC-review-020、E2E-TC-review-021 |
| expiry/F-07-AC-04 | 2 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-025 |
| expiry/F-07-AC-06 | 1 | 否；断言已有正证但必需TC尚阻塞 | 待验证 | E2E-TC-review-011 |
| expiry/F-07-AC-10 | 1 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-021、E2E-TC-review-022 |
| expiry/F-07-AC-12 | 1 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-025 |
| expiry/F-07-AC-13 | 1 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-021、E2E-TC-review-022、E2E-TC-review-023 |
| expiry/F-07-AC-14 | 2 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-019、E2E-TC-review-020、E2E-TC-review-021、E2E-TC-review-023、E2E-TC-review-041 |
| kit/F-02-AC-01 | 1 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-038 |
| kit/F-02-AC-02 | 1 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-005 |
| kit/F-02-AC-03 | 1 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-032 |
| kit/F-02-AC-04 | 2 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-036、E2E-TC-review-040 |
| kit/F-02-AC-05 | 1 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-037 |
| kit/F-02-AC-06 | 1 | N/A | 有据N/A | ②L1/单测工程责任；非③功能验收 |
| kit/F-03-AC-01 | 1 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-005、E2E-TC-review-032、E2E-TC-review-033 |
| kit/F-03-AC-02 | 1 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-032 |
| kit/F-03-AC-03 | 1 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-039 |
| kit/F-03-AC-04 | 1 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-039 |
| kit/F-03-AC-05 | 1 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-038、E2E-TC-review-039 |
| kit/F-04-AC-01 | 1 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-035 |
| kit/F-04-AC-02 | 2 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-035、E2E-TC-review-040 |
| kit/F-04-AC-03 | 2 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-006、E2E-TC-review-034 |
| kit/F-04-AC-04 | 1 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-034 |
| kit/F-04-AC-05 | 1 | N/A | 有据N/A | ②L1/单测工程责任；非③功能验收 |
| ledger/F-01-AC-09 | 1 | 否；必需断言出现FAIL | 不满足 | E2E-TC-review-009、E2E-TC-review-017；原FAIL及剩余贡献均保留 |
| ledger/F-01-AC-10 | 2 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-002、E2E-TC-review-012 |
| ledger/F-02-AC-10 | 1 | 否；必需断言出现FAIL | 不满足 | E2E-TC-review-002；原FAIL及剩余贡献均保留 |
| ledger/F-02-AC-11 | 1 | 否；断言已有正证但必需TC尚阻塞 | 待验证 | E2E-TC-review-012 |
| ledger/F-02-AC-12 | 1 | 否；断言已有正证但必需TC尚阻塞 | 待验证 | E2E-TC-review-012 |
| project/F-01-A1 | 1 | 是；断言与必需TC均PASS | 满足 | 已核本轮S/A原件；不外推范围 |
| project/F-01-A16 | 1 | 是；断言与必需TC均PASS | 满足 | 已核本轮S/A原件；不外推范围 |
| project/F-01-A17 | 3 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-026、E2E-TC-review-028、E2E-TC-review-030 |
| project/F-01-A21 | 2 | 否；必需断言出现FAIL | 不满足 | E2E-TC-review-002、E2E-TC-review-003、E2E-TC-review-004、E2E-TC-review-007、E2E-TC-review-010、E2E-TC-review-012、E2E-TC-review-029、E2E-TC-review-031；原FAIL及剩余贡献均保留 |
| project/F-01-A25 | 1 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-031 |
| project/F-01-A26 | 1 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-003、E2E-TC-review-031 |
| project/F-01-A27 | 2 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-029、E2E-TC-review-031 |
| project/F-01-A29 | 2 | 否；必需断言出现FAIL | 不满足 | E2E-TC-review-009、E2E-TC-review-017；原FAIL及剩余贡献均保留 |
| project/F-01-A30 | 1 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-015、E2E-TC-review-018、E2E-TC-review-021、E2E-TC-review-029、E2E-TC-review-031 |
| project/F-01-A35 | 1 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-018、E2E-TC-review-028 |
| todo/F-03-AC-01 | 1 | 否；断言已有正证但必需TC尚阻塞 | 待验证 | E2E-TC-review-003 |
| todo/F-03-AC-02 | 1 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-003、E2E-TC-review-014 |
| todo/F-03-AC-03 | 1 | 否；断言已有正证但必需TC尚阻塞 | 待验证 | E2E-TC-review-014 |
| todo/F-03-AC-04 | 1 | 否；断言已有正证但必需TC尚阻塞 | 待验证 | E2E-TC-review-014 |
| todo/F-03-AC-05 | 1 | 否；断言已有正证但必需TC尚阻塞 | 待验证 | E2E-TC-review-014 |
| todo/F-03-AC-06 | 1 | 否；断言已有正证但必需TC尚阻塞 | 待验证 | E2E-TC-review-014 |
| todo/F-03-AC-07 | 1 | 否；断言已有正证但必需TC尚阻塞 | 待验证 | E2E-TC-review-003 |
| todo/F-03-AC-08 | 1 | 否；断言已有正证但必需TC尚阻塞 | 待验证 | E2E-TC-review-014 |
| todo/F-03-AC-10 | 1 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-014 |
| todo/F-03-AC-11 | 2 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-014、E2E-TC-review-015、E2E-TC-review-019 |
| todo/F-03-AC-12 | 1 | 否；断言已有正证但必需TC尚阻塞 | 待验证 | E2E-TC-review-014 |
| todo/F-07-AC-01 | 1 | 是；断言与必需TC均PASS | 满足 | 已核本轮S/A原件；不外推范围 |
| todo/F-07-AC-03 | 1 | 是；断言与必需TC均PASS | 满足 | 已核本轮S/A原件；不外推范围 |
| todo/F-07-AC-04 | 1 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-018 |
| todo/F-07-AC-06 | 1 | 否；断言已有正证但必需TC尚阻塞 | 待验证 | E2E-TC-review-003 |
| todo/F-07-AC-07 | 1 | 是；断言与必需TC均PASS | 满足 | 已核本轮S/A原件；不外推范围 |
| todo/F-07-AC-10 | 4 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-018、E2E-TC-review-019、E2E-TC-review-020、E2E-TC-review-041 |
| todo/F-07-AC-11 | 1 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-015 |
| todo/F-07-AC-14 | 1 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-019、E2E-TC-review-020、E2E-TC-review-021 |
| weight/F-02-AC-01 | 1 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-026、E2E-TC-review-029 |
| weight/F-02-AC-03 | 1 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-026、E2E-TC-review-027 |
| weight/F-02-AC-04 | 1 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-026 |
| weight/F-02-AC-11 | 1 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-026 |
| weight/F-02-AC-15 | 1 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-031 |
| weight/F-02-AC-16 | 1 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-029 |
| weight/F-02-AC-17 | 1 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-029 |
| weight/F-02-AC-20 | 1 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-042 |
| weight/F-02-AC-22 | 2 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-028、E2E-TC-review-029 |
| weight/F-02-AC-23 | 2 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-029 |
| weight/F-03-AC-03 | 1 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-026 |
| weight/F-03-AC-19 | 2 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-027 |
| weight/F-03-AC-20 | 1 | 否；仍有BLOCKED/NOT-RUN必需贡献 | 待验证 | E2E-TC-review-020、E2E-TC-review-027 |

## ③唯一TC选集与五态核销

N=42。**PASS 7 + FAIL 2 + BLOCKED 11 + NOT-RUN 22 + N/A 0 = 42**。smoke 6=2/1/3/0/0；A 11=5/1/5/0/0；其余25=0/0/3/22/0。030/040/041仍是原始外部/控件阻塞。TC017新增todo缺陷仅补断言/BUG映射，不重复计TC。v1.0原初始0/0/4/38/0保存在[冻结稿](cycles/TEST-review-20261119-01/inputs/design-v1.0/coverage.md)。

| 模块责任归属 | 唯一TC集合 | 小计 |
|---|---|---:|
| project | E2E-TC-review-001、E2E-TC-review-017、E2E-TC-review-028、E2E-TC-review-030、E2E-TC-review-031 | 5 |
| ledger | E2E-TC-review-002、E2E-TC-review-012 | 2 |
| todo | E2E-TC-review-003、E2E-TC-review-010、E2E-TC-review-013、E2E-TC-review-014、E2E-TC-review-015、E2E-TC-review-019 | 6 |
| weight | E2E-TC-review-004、E2E-TC-review-026、E2E-TC-review-027、E2E-TC-review-029、E2E-TC-review-042 | 5 |
| kit | E2E-TC-review-005、E2E-TC-review-006、E2E-TC-review-032、E2E-TC-review-033、E2E-TC-review-034、E2E-TC-review-035、E2E-TC-review-036、E2E-TC-review-037、E2E-TC-review-038、E2E-TC-review-039、E2E-TC-review-040 | 11 |
| expiry | E2E-TC-review-007、E2E-TC-review-016 | 2 |
| shared | E2E-TC-review-008、E2E-TC-review-009、E2E-TC-review-011、E2E-TC-review-018、E2E-TC-review-020、E2E-TC-review-021、E2E-TC-review-022、E2E-TC-review-023、E2E-TC-review-024、E2E-TC-review-025、E2E-TC-review-041 | 11 |

- 设计覆盖：72/72适用AC有用例映射；原42TC均选中，P0 15/P1 27，可选与未选TC均0。
- AC核销：满足 **7/72**，不满足 **4/72**，待验证 **61/72**，另2工程N/A；已证断言但所属必需TC仍BLOCKED的AC保守记待验证，不抹去行级正证。
- 97断言行五态：PASS **23**、FAIL **4**、BLOCKED **19**、NOT-RUN **49**、N/A **2**；适用95行。部分贡献已跑且剩普通未跑的行仍为NOT-RUN，详情看行内证据；断言数不可与TC相减。
- ③本轮唯一TC通过率 **7/42**；17个唯一TC已尝试，030/040/041仅保原阻塞，其余22未跑。attempt可能多次，不把attempt数当TC；执行原件逐次保留。
- PASS：001、004、007、008、010、013、016。FAIL：002、017。BLOCKED：003、005、006、009、011、012、014、015、030、040、041。NOT-RUN：018–029、031–039、042（均前缀E2E-TC-review-）。
- 冒烟门槛未整体通过：002路由FAIL；003日期、005/006原生选图BLOCKED。已验证的独立贡献可支持无依赖的后续布景/分支，不能称整TC通过。批B/C/D尚无本检查点执行事实。
- 主去向互斥：95适用断言全归③本轮新执行；②采信0、③历史有效0，工程N/A2；源AC去重74、AC汇总74、原TC模块小计42，无重复计TC或无去向断言。
- v1.1只核事实与扩测去向，非周期终裁；原42/74/97分母保留。后续root正式编号增量前，下述扩测候选不能算已完成或已销账。

## 失败扩测与需求核销（v1.1检查点）

原计划F-read/commit的“任一假空/假零即扩四模块新建/编辑/删除、设置偏好、提醒内部写/备份”已被触发，不能只复测009/017。触发源：[ledger-002](bugs/E2E-BUG-ledger-002.md)、[ledger-003](bugs/E2E-BUG-ledger-003.md)、[todo-001](bugs/E2E-BUG-todo-001.md)；保存落点另由[ledger-001](bugs/E2E-BUG-ledger-001.md)触发来源/返回复核。以下是必需扩测去向，未跑不消失；当前无②采信或③历史有效引用可撤销。

| 影响面 | 原42内去向/下一检查点 | 固定扩测参数、可观察结果与依赖 |
|---|---|---|
| 四模块读取/坏字段/真实恢复 | 009、017；已有FAIL及未完成支保留 | 逐模块单坏记录/坏集合/API缺失；再混合1坏+1合法，不能静默过滤坏条并伪称全有效；其他3模块不受损、raw零写。ledger日期not-a-date/2026-02-30与合法历史日期/真空正控；金额bad与1分/12345分正控，数字字符串可计算不直接认同坏值。todo整条null对合法task且dueISO=null/空串、真正tasks=[]；后两种合法空日期/空集合不得误伤。记录同页重试与冷换源分开，009启动首读注入依赖仍保留。 |
| 四模块新增及后续写不潜伏 | 002、003、004、007、010、012、029；必要时复跑，不覆盖原结果 | 坏源下从真实可达入口尝试保存；无入口即记录受阻，不调用handler。恢复后新建只1条；首次写失败后第二合法写/冷读仍保其他id/金额/克值。010的原PASS只覆盖其原合法/坏JSON样本，null新增参数尚未执行。 |
| todo状态事务/类别写 | 013、014、015、016、019 | 读恢复后完成/撤销/取消完成及删除生成后继、清除已完成、分类改名；核每个id和独立新草稿。已有正证保留，null混合数据新增参数未跑。不得用undo=null代清后旧事件验证。 |
| 删除/清空与维护恢复 | 002、012、015、018、019、021、022、023，缺的单对象动作见候选 | 原生确认保独立边界；原坏文快照+新读，失败不覆写、成功清理明示范围。清理恢复期间不得假空/假成功；五键与副本/日志按原矩阵，不能因显示缺陷把破坏性清空当修复。 |
| 设置偏好/内部提醒写/密钥与队列 | 012、024、026、029、031，提醒动作缺口见候选 | 读异常存在时尝试真实设置动作；不能顺便提交被过滤的业务库。解除后免打扰/单位/提醒变化只改预期字段，其他对象原文不丢。内部提醒写须从真实提醒操作触发，不能直接调用store。 |
| 备份完整性与敏感信息 | 025（B批优先），008合法备份正控已PASS | 增加ledger坏金额/坏日期及todo null/混合记录；可恢复的数据须完整保留，不可输出过滤后的假空成功备份；如拒绝导出须明确错误与可操作出口。与维护恢复日志组合，敏感项不出备份。原文同对象前后新读。 |
| 聚合/编辑删除后重新计算及落点 | 028、029、031；ledger001原复现002 | 各模块新增成功/取消、来源返回及编辑删除后聚合；当前月/历史月分清、同id定位；004/007已过贡献不代替031。来源补充未覆盖者按候选登记。 |

原42未覆盖的以下4个候选组，均为**P1/必需/高风险/非冒烟建议**，尚未领TC编号、未加入42/74/97分母。主理人先分配新编号并在新版登记分母增量，再执行；每组可按实际步骤拆为多TC，不能先声称仅+4TC。候选共同继承test-cases的本机角色、K6精确快照/恢复、合成id及真实操作协议；坏源/写失败/解除故障为参数，正向与失败后第二写均须同对象新读。旧结果不被候选覆盖。

| 候选责任/来源 | 可执行步骤与独立预期 | 依赖/待编号原因 |
|---|---|---|
| ledger编辑与未知日期修正；F01异常表§10第77行、F02-AC13/20及§8 | 以A坏日期+B合法账准备→真实未知日期/修正入口→编辑A有效日期或金额，取消/首写失败/重试成功分别核A原值或同id新值、B不变；再真实设置成功写并冷读；回同id详情及原筛选。未知日期入口不存在时保FAIL不可绕过。 | ledger002修复交接后原复现+扩测；现42无账目编辑完整链。 |
| todo未完成详情编辑；F01-AC17/20 | 合法B及独立新草稿A；坏源恢复后详情编辑B→取消→再编辑首写失败→重试；只改B，id/source/createdAt不变，新建仍恢复A；对象消失提示且不偷偷新建。null混合记录时不得通过编辑把原坏记录静默删除。 | 原42只有新增/完成/清理，未含详情编辑；单条删除不得发明，现有删除路径是后继回滚/清除已完成/清空待办，已分别列014/015/018。 |
| expiry详情编辑/删除及提醒内部写；F03-AC03/04/05/06、project A30；提醒规则按既有需求确认后编号 | 首页与提醒中心各取来源→详情编辑取消/失败/成功→同id详情→回来源；删除取消/失败留详情原数据，成功才回来源并重算角标；日期无效应保修正出口。与坏源恢复及下一设置写组合核A/B，提醒状态只能经真实已有入口改变。 | 现42未含详情编辑/单件删除/真实提醒动作完整链；具体提醒AC须root在编号前核源，不把未知规则写成断言。 |
| weight详情删除失败/成功；F06-AC15及§“详情、编辑、删除与末条恢复” | 目标设置在、两条及末条数据→从列表/首页详情删除取消→首写失败→下一无关合法写→冷读仍同id/克值→重试成功→来源相邻行或真空态，目标仍可管理。 | 031仅核删除后聚合，未覆盖完整失败/第二写潜伏；原生确认可靠路径仍是执行依赖。 |

**Q-TR-002已核为明确实现违约**，root正式登记E2E-BUG-todo-001（P2/open），映射既有project/F-01-A29/a1与TC017，不重复计TC。依据project/prd.md:128禁止无效记录被静默排除后伪零；todo/F07:50/66/94–102/137分别要求迁移不丢数据、允许的是dueISO=null/空字符串、task必需字段、坏存储错误出口。D214（decisions.md:309）冻结信封及时间语义，没有整条task=null过滤许可。

旧迁移已定向回原件：development/project/history/DEV-review-20261117-01-before/data-model-v1.1.md:124–134的M9为合法三条待办备份，M10区分读错与合法空；development/project/tests/DEV-project-20261113-01/qa-batch0/qa-rerun-M1-M11.txt及同目录qa-verify-export-contract.js:143–172只有坏JSON、未知版本、缺键合法空，没有null条目许可。此核查仅排除所谓旧约定，不采信旧PASS。运行反例为A-fixture `TC017-a2-todo-null-record-{fixture,seed-read,overview,module,check}.json`：总览todoError=false/0项/还没有待办，模块loadError=false/empty=true，main/todo raw均未改；仅确认伪空，未声称数据已物理删除。

Q-TR-001仍BLOCKED：items非数组应重置还是单卡错误的相反基准未裁决。该争议不阻塞非法JSON正常保全、deviceId、B批独立清理/备份支；相关终态不得自行选择。v1.1以smoke+A为检查点，B/C/D及上述扩测未产出结果；后续批次完成再全量更新。
