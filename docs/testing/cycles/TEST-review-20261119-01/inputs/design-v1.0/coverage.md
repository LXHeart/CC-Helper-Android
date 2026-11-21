# 覆盖矩阵：TEST-review-20261119-01（唯一当前稿）

版本 **v1.0**；2026-11-19 Asia/Shanghai；作者③设计席。范围由C-020/D-222指定CR001–015、DQ001及共享依赖core影响；源码198文件快照见[inputs/source-baseline.json](cycles/TEST-review-20261119-01/inputs/source-baseline.json)。范围清单以下逐源列出，不使用上一周期104AC作新分母。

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

本表合并模板“全量去向”和“断言映射”，避免同一断言出现两份主去向。TC列为必需证据组合，涉及多TC须全部完成；test-cases各条“必需贡献”给出实际子场景，不能把复合AC全文在单TC下当作已覆盖；同TC可关联多个AC，但只计一次TC。初始BLOCKED仅为明确基准/能力/外部前提缺口，其余NOT-RUN。无新执行证据，所有适用AC待验证；行内NOT-RUN/BLOCKED不代表产品已失败。

| AC/必需断言 | 独立可观察预期 | 唯一主去向/TC | ③当前事实 | 验收证据来源/有效性 | AC断言满足/下一步 |
|---|---|---|---|---|---|
| project/F-01-A1/a1 | 冷启动与模块根页返回固定总览；标题可访问，无旧物品TabBar或新增全局设置 | ③本轮新实测：E2E-TC-review-001 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| project/F-01-A16/a1 | 四快捷各一次到对应新增，未先去首页/列表，未自动录音，四模块记录均不增加 | ③本轮新实测：E2E-TC-review-001 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| project/F-01-A17/a1 | 四快捷空表/已填未保存取消均回原总览实例及滚动；无业务写入；todo草稿可重开 | ③本轮新实测：E2E-TC-review-028 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| project/F-01-A17/a2 | 日期/单位/识别子层返回先关子层，第二次才取消表单 | ③本轮新实测：E2E-TC-review-026、E2E-TC-review-028 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| project/F-01-A17/a3 | 返回后焦点回对应发起快捷，须控件级可观察证据 | ③本轮新实测：E2E-TC-review-030 | BLOCKED（外部/控件证据） | 无适用证据；未生成PASS | 解决该TC明确阻塞，再按原入口执行 |
| project/F-01-A21/a1 | 四新增成功按各模块保存规则返回，总览下次显示已提交数据 | ③本轮新实测：E2E-TC-review-002、E2E-TC-review-003、E2E-TC-review-004、E2E-TC-review-007、E2E-TC-review-031 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| project/F-01-A21/a2 | 四新增写失败留原表单/内容，无成功提示或虚增，修复故障后只写一条 | ③本轮新实测：E2E-TC-review-010、E2E-TC-review-012、E2E-TC-review-029 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| project/F-01-A25/a1 | 今日10分+20分支出、10000分收入显示¥0.30/¥100.00及3笔；昨天及月筛选不影响 | ③本轮新实测：E2E-TC-review-031 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| project/F-01-A26/a1 | 今日未完成2/逾期1/无日1/未来1/完成今日1显示2与1；完成今日项后1，撤销后2 | ③本轮新实测：E2E-TC-review-003、E2E-TC-review-031 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| project/F-01-A27/a1 | 按业务date与同日createdAt取最近两条；历史晚补记不冒充最新；0条无0体重，1条无差值 | ③本轮新实测：E2E-TC-review-031 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| project/F-01-A27/a2 | 克先相减再转单位；编辑/删除后更新，单位立即一致 | ③本轮新实测：E2E-TC-review-029、E2E-TC-review-031 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| project/F-01-A29/a1 | 单模块API/集合/记录字段/读取异常时该卡显示读取失败与查看出口，不把坏值显示为0/null；其他卡可用 | ③本轮新实测：E2E-TC-review-009、E2E-TC-review-017 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| project/F-01-A29/a2 | 解除故障后重试/再渲染真实新读并恢复现算，零自动seed/业务写/识别/授权 | ③本轮新实测：E2E-TC-review-009、E2E-TC-review-017 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| project/F-01-A30/a1 | 编辑、删除、完成、取消完成、局部/全清、重置演示后四卡读取当前状态；不覆盖单位/筛选/记录 | ③本轮新实测：E2E-TC-review-015、E2E-TC-review-018、E2E-TC-review-021、E2E-TC-review-029、E2E-TC-review-031 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| project/F-01-A35/a1 | 待办/记账/体重设置进入统一中心对应分组；返回原来源状态，不跳expiry | ③本轮新实测：E2E-TC-review-018、E2E-TC-review-028 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| expiry/F-01-AC-03/a1 | 非法JSON原文先保全且读回一致，成功恢复显示提示/空态，再次启动不重复提示 | ③本轮新实测：E2E-TC-review-011 | NOT-RUN | 无适用证据；未生成PASS | 独立可执行，按TC011非法JSON/设备标识分支新跑；不等待结构终态争议 |
| expiry/F-01-AC-03/a2 | 合法JSON但items非数组的旧DoD20“保副本并重置”与当前A29/IF-05“模块错误不覆盖”存在基准冲突；原文必须保留，业务终态待主理人确认适用规则 | ③本轮新实测：E2E-TC-review-011 | BLOCKED（基准冲突） | 无适用证据；未生成PASS | 解决该TC明确阻塞，再按原入口执行 |
| expiry/F-04-AC-01/a1 | 分类全列表/每类物品数、默认三类固定在前且不可改名、自定义新建入口与创建时间倒序正确 | ③本轮新实测：E2E-TC-review-007 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| expiry/F-04-AC-01/a2 | 自定义重命名可用；PRD§6.4名称1–10字且同名不得产生重复，跨入口竞争也保持唯一 | ③本轮新实测：E2E-TC-review-016 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| expiry/F-04-AC-03/a1 | 来源物品表单的分类弹层取消/遮罩/适用返回均保草稿及原分类，不创建分类 | ③本轮新实测：E2E-TC-review-007 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| expiry/F-04-AC-03/a2 | 创建写失败留分类名称可重试，失败没有新增；重试只建一条 | ③本轮新实测：E2E-TC-review-016 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| expiry/F-05-AC-11/a1 | 全清确认明示四模块、共享密钥及不可恢复；取消零写且所有已存数据/临时态保留 | ③本轮新实测：E2E-TC-review-021 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| expiry/F-05-AC-11/a2 | 失败保全部模块、密钥、损坏副本、草稿/识别/详情；恢复未完如实阻断，不显示已清空 | ③本轮新实测：E2E-TC-review-022、E2E-TC-review-023、E2E-TC-review-024 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| expiry/F-05-AC-12/a1 | 全清成功留设置完成，四模块为空、仅默认分类、weight默认设置、共享密钥及损坏副本清除 | ③本轮新实测：E2E-TC-review-021 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| expiry/F-05-AC-12/a2 | 成功后旧详情、草稿、识别结果/迟到回调失效，不能复活业务记录 | ③本轮新实测：E2E-TC-review-019、E2E-TC-review-020、E2E-TC-review-021 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| expiry/F-07-AC-04/a1 | App备份为紧凑JSON，既有11键加todo共12键，schema与当前库一致，四模块当前数据完整 | ③本轮新实测：E2E-TC-review-008 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| expiry/F-07-AC-04/a2 | 读库错误/恢复未完拒绝假空备份，显示可恢复出口 | ③本轮新实测：E2E-TC-review-025 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| expiry/F-07-AC-06/a1 | 有效主库冷启deviceId保持；损坏恢复沿用prefs的旧deviceId，恢复前后相同 | ③本轮新实测：E2E-TC-review-011 | NOT-RUN | 无适用证据；未生成PASS | 独立可执行，按TC011非法JSON/设备标识分支新跑；不等待结构终态争议 |
| expiry/F-07-AC-10/a1 | 全清成功损坏副本不存在；失败时副本原文仍在，不提前丢失 | ③本轮新实测：E2E-TC-review-021、E2E-TC-review-022 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| expiry/F-07-AC-12/a1 | App备份含ledgerEntries与同构todo，不含aiKey/deviceId/defaultTool/内部恢复日志 | ③本轮新实测：E2E-TC-review-008、E2E-TC-review-025 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| expiry/F-07-AC-13/a1 | 全清取消/失败后模块、密钥、草稿、识别结果及详情引用保持，不显示已清空 | ③本轮新实测：E2E-TC-review-021、E2E-TC-review-022、E2E-TC-review-023 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| expiry/F-07-AC-14/a1 | 全清成功真实空态；旧详情/草稿/识别回调不复活；恢复未知期间不得冒称成功 | ③本轮新实测：E2E-TC-review-019、E2E-TC-review-020、E2E-TC-review-021、E2E-TC-review-023 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| ledger/F-01-AC-09/a1 | 读取失败进入/重试显示错误与重试，不伪空态不清数据；解除后能新读恢复 | ③本轮新实测：E2E-TC-review-009、E2E-TC-review-017 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| ledger/F-01-AC-10/a1 | 全库1笔删除取消原账仍在；成功回全空态 | ③本轮新实测：E2E-TC-review-002 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| ledger/F-01-AC-10/a2 | 删除写失败原账仍在；下一次无关设置成功及冷读仍保同id/金额 | ③本轮新实测：E2E-TC-review-012 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| ledger/F-02-AC-10/a1 | 本月合法新增回本月首页，计数+1且正确日期组可见，排序不乱 | ③本轮新实测：E2E-TC-review-002 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| ledger/F-02-AC-11/a1 | 保存写失败提示重试、全部字段保留且无新账；解除后重试仅保存一笔 | ③本轮新实测：E2E-TC-review-012 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| ledger/F-02-AC-12/a1 | 快速连点保存仅写1条，保存中不可重复提交 | ③本轮新实测：E2E-TC-review-012 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| todo/F-03-AC-01/a1 | 完成提交后原段移除、已完成计数+1、撤销条出现；挂起/失败不能形成持久成功 | ③本轮新实测：E2E-TC-review-003、E2E-TC-review-013 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| todo/F-03-AC-02/a1 | 持久完成后5秒内撤销，同id回原分段、计数还原、撤销条消失 | ③本轮新实测：E2E-TC-review-003、E2E-TC-review-014 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| todo/F-03-AC-03/a1 | 超过5秒撤销条消失，任务仍在已完成段，重启不回滚 | ③本轮新实测：E2E-TC-review-014 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| todo/F-03-AC-04/a1 | 每周重复任务完成生成一条同名source=repeat后继，并提示已生成下一条 | ③本轮新实测：E2E-TC-review-014 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| todo/F-03-AC-05/a1 | 已完成展开取消完成后，按dueISO回未完成段，计数减1 | ③本轮新实测：E2E-TC-review-014 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| todo/F-03-AC-06/a1 | 重复任务5秒内撤销同时移除该次生成的后继，其他记录不变 | ③本轮新实测：E2E-TC-review-014 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| todo/F-03-AC-07/a1 | 勾选完成为一步，无确认弹窗 | ③本轮新实测：E2E-TC-review-003 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| todo/F-03-AC-08/a1 | 已完成勾选框操作无效果；长期恢复须走取消完成 | ③本轮新实测：E2E-TC-review-014 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| todo/F-03-AC-10/a1 | 当前tab最后一条完成后显示筛选空态及撤销；4999ms可回、5000ms不再快速撤销但可取消完成 | ③本轮新实测：E2E-TC-review-014 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| todo/F-03-AC-11/a1 | 连续完成A/B只撤销最新B及其后继，不损A；并发独立页修改均保留 | ③本轮新实测：E2E-TC-review-013、E2E-TC-review-014 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| todo/F-03-AC-11/a2 | 清除已完成/清空后触发旧撤销，目标及后继均不复活，计数一致 | ③本轮新实测：E2E-TC-review-015、E2E-TC-review-019 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| todo/F-03-AC-12/a1 | 完成/撤销/取消完成分别写失败，原条/后继/计数不变，无假成功，重试可用 | ③本轮新实测：E2E-TC-review-013、E2E-TC-review-014 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| todo/F-07-AC-01/a1 | 本机3条时设置待办分组显示3条与导出/清空两动作 | ③本轮新实测：E2E-TC-review-008 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| todo/F-07-AC-03/a1 | App备份todo与存储同构且updatedAt不重写，不含识别密钥 | ③本轮新实测：E2E-TC-review-008 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| todo/F-07-AC-04/a1 | 清空待办成功只移除todo；其他三模块数据、草稿、识别密钥保持 | ③本轮新实测：E2E-TC-review-018 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| todo/F-07-AC-06/a1 | 完成一条后重启仍已完成，跨页操作不丢其他合法更新 | ③本轮新实测：E2E-TC-review-003、E2E-TC-review-013 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| todo/F-07-AC-07/a1 | 新增写失败提示保存失败并保字段，列表无该条，故障解除后可保存 | ③本轮新实测：E2E-TC-review-010 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| todo/F-07-AC-10/a1 | 局部清空取消/失败保记录、未存草稿、有效撤销/识别状态；成功失效todo且不伤其他模块/密钥 | ③本轮新实测：E2E-TC-review-018、E2E-TC-review-020 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| todo/F-07-AC-10/a2 | 成功后真实返回各原表单、重开todo空新增；草稿不复活 | ③本轮新实测：E2E-TC-review-018 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| todo/F-07-AC-10/a3 | 清后触发旧撤销与迟到识别，原任务和临时结果不复活 | ③本轮新实测：E2E-TC-review-019、E2E-TC-review-020 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| todo/F-07-AC-11/a1 | 清除已完成确认准确含早于7天的2条；仅删完成，保未完成1及新建草稿A，留合法出口 | ③本轮新实测：E2E-TC-review-015 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| todo/F-07-AC-14/a1 | 全清成功后待办真实空态，旧草稿、临时识别及撤销引用失效 | ③本轮新实测：E2E-TC-review-019、E2E-TC-review-020、E2E-TC-review-021 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| weight/F-02-AC-01/a1 | 新表数值空、今日、偏好单位，保存禁用；不同会话不残留编辑态 | ③本轮新实测：E2E-TC-review-004、E2E-TC-review-026、E2E-TC-review-029 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| weight/F-02-AC-03/a1 | 67.5公斤保存后新读weightG=67500，onShow往返不改数值与单位 | ③本轮新实测：E2E-TC-review-004、E2E-TC-review-026、E2E-TC-review-027 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| weight/F-02-AC-04/a1 | 135斤保存后新读weightG=67500，精确换算且只保存一次 | ③本轮新实测：E2E-TC-review-004、E2E-TC-review-026 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| weight/F-02-AC-11/a1 | 135斤改公斤弹二次确认并说明135将表示135公斤；取消数值/单位均保留 | ③本轮新实测：E2E-TC-review-026 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| weight/F-02-AC-15/a1 | 首页来源保存回首页，新记录可见计数+1；历史补记不冒充今日 | ③本轮新实测：E2E-TC-review-004、E2E-TC-review-031 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| weight/F-02-AC-16/a1 | 落盘失败留全部已填内容和来源，提示重试；再次保存仅1条 | ③本轮新实测：E2E-TC-review-029 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| weight/F-02-AC-17/a1 | 连点保存仅1条，保存中禁用 | ③本轮新实测：E2E-TC-review-029 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| weight/F-02-AC-20/a1 | 375×812视口保存按钮可见；无需先滚动即可点击合法保存 | ③本轮新实测：E2E-TC-review-042 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| weight/F-02-AC-22/a1 | 列表滚动→新增→语音辅助返回同表单保输入，取消回来源；再新增为空/今日/偏好单位 | ③本轮新实测：E2E-TC-review-028 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| weight/F-02-AC-22/a2 | 列表来源保存定位新记录；总览来源保存按规则回体重首页 | ③本轮新实测：E2E-TC-review-029 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| weight/F-02-AC-23/a1 | 语音记录编辑取消零提交；再编辑保存只改该id，source/rawText/createdAt保留且edited=true | ③本轮新实测：E2E-TC-review-029 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| weight/F-02-AC-23/a2 | 编辑后按新日期定位，详情按来源返回；新建不残留编辑 | ③本轮新实测：E2E-TC-review-029 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| weight/F-03-AC-03/a1 | 无key语音入口灰态并标需密钥；点击不申请麦克风、不发识别请求 | ③本轮新实测：E2E-TC-review-026 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| weight/F-03-AC-19/a1 | 已有135斤、手选昨天及备注，确认67.5公斤/今天/另备注候选后整组原值保留；未触碰空字段可补 | ③本轮新实测：E2E-TC-review-027 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| weight/F-03-AC-19/a2 | 显式点当前单位、手动删空备注、显式选今天均保意图；取消选择不产生意图；保存失败/重试/onShow不解除保护 | ③本轮新实测：E2E-TC-review-027 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| weight/F-03-AC-20/a1 | 取消识别/另开会话/清空后旧回调无效不复活；直接保存失败留候选与来源，数据不增，重试只1条 | ③本轮新实测：E2E-TC-review-020、E2E-TC-review-027 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| kit/F-02-AC-01/a1 | 压缩/拼图及共用图片链路源码零wx.request/uploadFile/识别调用；运行不触发这些网络动作 | ③本轮新实测：E2E-TC-review-038 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| kit/F-02-AC-02/a1 | 真实4000×3000图片在当前IDE成功解码处理，有预览和实际文件，不白屏/崩溃 | ③本轮新实测：E2E-TC-review-005 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| kit/F-02-AC-03/a1 | 压不到200KB时显示实测最接近值及建议，不显示已压到200KB；最多5次 | ③本轮新实测：E2E-TC-review-032 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| kit/F-02-AC-04/a1 | 受控权限拒绝显示独立文案+去设置且保预览，系统失败不同；实际点击去设置仅调一次入口 | ③本轮新实测：E2E-TC-review-036 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| kit/F-02-AC-04/a2 | 真实设备拒绝/去设置/再授权后保存，系统权限及实际相册行为符合承诺 | ③本轮新实测：E2E-TC-review-040 | BLOCKED（外部/控件证据） | 无适用证据；未生成PASS | 解决该TC明确阻塞，再按原入口执行 |
| kit/F-02-AC-05/a1 | 离页与连续再导出只清理本次临时文件；临时目录新增差额归零，原文件不删 | ③本轮新实测：E2E-TC-review-037 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| kit/F-02-AC-06/a1 | 纯逻辑置L1且裸require/单测覆盖：②工程门禁责任，③功能验收不重跑 | 有据N/A：②工程责任；保留需求 | N/A（②工程责任） | N/A：设计师依职责评估，2026-11-19 | 不纳③业务门槛；②负责原工程证据 |
| kit/F-03-AC-01/a1 | 压缩达标/未达标均显示实测值；显示与被测真实产物一致，保存复用同一路径 | ③本轮新实测：E2E-TC-review-005、E2E-TC-review-032、E2E-TC-review-033 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| kit/F-03-AC-02/a1 | 压不到目标含实测值与下一步建议，不含已压到字样；失败测量不当0KB成功 | ③本轮新实测：E2E-TC-review-032 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| kit/F-03-AC-03/a1 | 透明PNG转JPEG真实产物背景白且无黑边，界面显示填白提示 | ③本轮新实测：E2E-TC-review-039 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| kit/F-03-AC-04/a1 | 水印平铺真实产物有逐行错位，保持预览与导出一致 | ③本轮新实测：E2E-TC-review-039 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| kit/F-03-AC-05/a1 | 压缩/尺寸格式/水印导出均经过共同saveToAlbum出口，实际保存参数与产物一致 | ③本轮新实测：E2E-TC-review-038、E2E-TC-review-039 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| kit/F-04-AC-01/a1 | 3×3切图预览可见1–9行优先序号，真实导出文件顺序/命名对应，比例/余数不变形 | ③本轮新实测：E2E-TC-review-035 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| kit/F-04-AC-02/a1 | 9张第3张受控系统失败仍尝试余下，汇总8成1败并说明原因；全成/全败也准确 | ③本轮新实测：E2E-TC-review-035 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| kit/F-04-AC-02/a2 | 真实系统相册按序落地；真实普通失败/权限拒绝的结果与汇总一致，未尝试量如实 | ③本轮新实测：E2E-TC-review-040 | BLOCKED（外部/控件证据） | 无适用证据；未生成PASS | 解决该TC明确阻塞，再按原入口执行 |
| kit/F-04-AC-03/a1 | 3图真实调序/删除后缩略图、预览及实际文件同一顺序/数量；gap0/10/20/40均入产物 | ③本轮新实测：E2E-TC-review-006 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| kit/F-04-AC-03/a2 | 各图统一宽等比缩放且四角不裁切；小宽/非方图与宽1000→640保持同一比例 | ③本轮新实测：E2E-TC-review-006、E2E-TC-review-034 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| kit/F-04-AC-04/a1 | 20张禁继续添加；总高8000可处理，8001拦截且保存不可用、给分批说明 | ③本轮新实测：E2E-TC-review-034 | NOT-RUN | 无适用证据；未生成PASS | 按TC执行并回写run/证据；当前待验证 |
| kit/F-04-AC-05/a1 | 等分/统一宽尺寸计算在L1且有含余数单测：②工程门禁责任，③不重跑 | 有据N/A：②工程责任；保留需求 | N/A（②工程责任） | N/A：设计师依职责评估，2026-11-19 | 不纳③业务门槛；②负责原工程证据 |
| todo/F-07-AC-10/a4 | 真实服务在途识别于局部清空后不可回填（AD016真实边界）；失败/取消仍保该会话有效性 | ③本轮新实测：E2E-TC-review-041 | BLOCKED（外部/控件证据） | 无适用证据；未生成PASS | 解决该TC明确阻塞，再按原入口执行 |
| expiry/F-07-AC-14/a2 | 真实服务迟到结果于全清成功后不可回填四模块（AD016真实边界） | ③本轮新实测：E2E-TC-review-041 | BLOCKED（外部/控件证据） | 无适用证据；未生成PASS | 解决该TC明确阻塞，再按原入口执行 |

## ②采信与③历史证据（独立计数）

②采信候选 **0条断言/0个AC**；批准0。当前42TC全部选中且必需，故不能同时放入采信候选。开发A1/A2/A3/B记录和recheck-4-testing仅提供风险、失败边界、原编号线索；工程1002/1002不构成功能证据。尚未逐条回原run核全套版本/断言双向映射，因此不批准任何历史PASS。以后若新增未选低风险断言，必须先核原件且证明当前无影响，记录审批人/日期；不能减去本轮P0/P1。

③历史有效证据 **0条断言/0个AC**；旧104AC及旧PASS只保留为真实来源的历史事实。本轮源码/存储/清空共享依赖改变，未有无影响审核支持引用；不得将旧③标为②采信。

来源审查记录：②`reviews/DEV-review-20261117-01/recheck-4-testing.md` 已定向读取；它指出原TC016-R4-02/03/04在settings只读取旧表单对象，未回栈顶；本轮018要求真实返回新读。原05c仅undo=null，未触发清后旧引用；本轮019保留必测。原06b无key无请求；本轮041保留BLOCKED。以上映射是**缺口追溯，不是采信候选**；不产生②采信计数。

## AC汇总

| AC-ID | 必需断言数 | ③必测通过 | AC结论 | 未完成去向 |
|---|---:|---|---|---|
| expiry/F-01-AC-03 | 2 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-011 |
| expiry/F-04-AC-01 | 2 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-007、E2E-TC-review-016 |
| expiry/F-04-AC-03 | 2 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-007、E2E-TC-review-016 |
| expiry/F-05-AC-11 | 2 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-021、E2E-TC-review-022、E2E-TC-review-023、E2E-TC-review-024 |
| expiry/F-05-AC-12 | 2 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-019、E2E-TC-review-020、E2E-TC-review-021 |
| expiry/F-07-AC-04 | 2 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-008、E2E-TC-review-025 |
| expiry/F-07-AC-06 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-011 |
| expiry/F-07-AC-10 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-021、E2E-TC-review-022 |
| expiry/F-07-AC-12 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-008、E2E-TC-review-025 |
| expiry/F-07-AC-13 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-021、E2E-TC-review-022、E2E-TC-review-023 |
| expiry/F-07-AC-14 | 2 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-019、E2E-TC-review-020、E2E-TC-review-021、E2E-TC-review-023、E2E-TC-review-041 |
| kit/F-02-AC-01 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-038 |
| kit/F-02-AC-02 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-005 |
| kit/F-02-AC-03 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-032 |
| kit/F-02-AC-04 | 2 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-036、E2E-TC-review-040 |
| kit/F-02-AC-05 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-037 |
| kit/F-02-AC-06 | 1 | N/A | 有据N/A | ②L1/单测工程责任；非③功能验收 |
| kit/F-03-AC-01 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-005、E2E-TC-review-032、E2E-TC-review-033 |
| kit/F-03-AC-02 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-032 |
| kit/F-03-AC-03 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-039 |
| kit/F-03-AC-04 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-039 |
| kit/F-03-AC-05 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-038、E2E-TC-review-039 |
| kit/F-04-AC-01 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-035 |
| kit/F-04-AC-02 | 2 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-035、E2E-TC-review-040 |
| kit/F-04-AC-03 | 2 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-006、E2E-TC-review-034 |
| kit/F-04-AC-04 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-034 |
| kit/F-04-AC-05 | 1 | N/A | 有据N/A | ②L1/单测工程责任；非③功能验收 |
| ledger/F-01-AC-09 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-009、E2E-TC-review-017 |
| ledger/F-01-AC-10 | 2 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-002、E2E-TC-review-012 |
| ledger/F-02-AC-10 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-002 |
| ledger/F-02-AC-11 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-012 |
| ledger/F-02-AC-12 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-012 |
| project/F-01-A1 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-001 |
| project/F-01-A16 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-001 |
| project/F-01-A17 | 3 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-026、E2E-TC-review-028、E2E-TC-review-030 |
| project/F-01-A21 | 2 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-002、E2E-TC-review-003、E2E-TC-review-004、E2E-TC-review-007、E2E-TC-review-010、E2E-TC-review-012、E2E-TC-review-029、E2E-TC-review-031 |
| project/F-01-A25 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-031 |
| project/F-01-A26 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-003、E2E-TC-review-031 |
| project/F-01-A27 | 2 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-029、E2E-TC-review-031 |
| project/F-01-A29 | 2 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-009、E2E-TC-review-017 |
| project/F-01-A30 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-015、E2E-TC-review-018、E2E-TC-review-021、E2E-TC-review-029、E2E-TC-review-031 |
| project/F-01-A35 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-018、E2E-TC-review-028 |
| todo/F-03-AC-01 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-003、E2E-TC-review-013 |
| todo/F-03-AC-02 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-003、E2E-TC-review-014 |
| todo/F-03-AC-03 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-014 |
| todo/F-03-AC-04 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-014 |
| todo/F-03-AC-05 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-014 |
| todo/F-03-AC-06 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-014 |
| todo/F-03-AC-07 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-003 |
| todo/F-03-AC-08 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-014 |
| todo/F-03-AC-10 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-014 |
| todo/F-03-AC-11 | 2 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-013、E2E-TC-review-014、E2E-TC-review-015、E2E-TC-review-019 |
| todo/F-03-AC-12 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-013、E2E-TC-review-014 |
| todo/F-07-AC-01 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-008 |
| todo/F-07-AC-03 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-008 |
| todo/F-07-AC-04 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-018 |
| todo/F-07-AC-06 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-003、E2E-TC-review-013 |
| todo/F-07-AC-07 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-010 |
| todo/F-07-AC-10 | 4 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-018、E2E-TC-review-019、E2E-TC-review-020、E2E-TC-review-041 |
| todo/F-07-AC-11 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-015 |
| todo/F-07-AC-14 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-019、E2E-TC-review-020、E2E-TC-review-021 |
| weight/F-02-AC-01 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-004、E2E-TC-review-026、E2E-TC-review-029 |
| weight/F-02-AC-03 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-004、E2E-TC-review-026、E2E-TC-review-027 |
| weight/F-02-AC-04 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-004、E2E-TC-review-026 |
| weight/F-02-AC-11 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-026 |
| weight/F-02-AC-15 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-004、E2E-TC-review-031 |
| weight/F-02-AC-16 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-029 |
| weight/F-02-AC-17 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-029 |
| weight/F-02-AC-20 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-042 |
| weight/F-02-AC-22 | 2 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-028、E2E-TC-review-029 |
| weight/F-02-AC-23 | 2 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-029 |
| weight/F-03-AC-03 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-026 |
| weight/F-03-AC-19 | 2 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-027 |
| weight/F-03-AC-20 | 1 | 否；尚无本轮执行 | 待验证 | E2E-TC-review-020、E2E-TC-review-027 |

## ③唯一TC选集与五态核销

N=42。PASS 0 + FAIL 0 + BLOCKED 4 + NOT-RUN 38 + N/A 0 = 42。TC011是混合状态：基准冲突支BLOCKED，独立JSON损坏可执行；整TC未可PASS。TC030/040/041是控件/真实平台前提受阻。执行席实际预检如解除障碍，只先改可执行性，不能自动改PASS。

| 模块责任归属 | 唯一TC集合 | 小计 |
|---|---|---:|
| project | E2E-TC-review-001、E2E-TC-review-017、E2E-TC-review-028、E2E-TC-review-030、E2E-TC-review-031 | 5 |
| ledger | E2E-TC-review-002、E2E-TC-review-012 | 2 |
| todo | E2E-TC-review-003、E2E-TC-review-010、E2E-TC-review-013、E2E-TC-review-014、E2E-TC-review-015、E2E-TC-review-019 | 6 |
| weight | E2E-TC-review-004、E2E-TC-review-026、E2E-TC-review-027、E2E-TC-review-029、E2E-TC-review-042 | 5 |
| kit | E2E-TC-review-005、E2E-TC-review-006、E2E-TC-review-032、E2E-TC-review-033、E2E-TC-review-034、E2E-TC-review-035、E2E-TC-review-036、E2E-TC-review-037、E2E-TC-review-038、E2E-TC-review-039、E2E-TC-review-040 | 11 |
| expiry | E2E-TC-review-007、E2E-TC-review-016 | 2 |
| shared | E2E-TC-review-008、E2E-TC-review-009、E2E-TC-review-011、E2E-TC-review-018、E2E-TC-review-020、E2E-TC-review-021、E2E-TC-review-022、E2E-TC-review-023、E2E-TC-review-024、E2E-TC-review-025、E2E-TC-review-041 | 11 |

- 设计覆盖：72/72适用AC有用例映射；映射完整不表示基准冲突已解或已满足。
- 验收满足：0/72；当前全部适用AC待验证，任一必需断言失败后该AC不满足，即使其他断言通过。
- ③本轮执行通过率0/42；BLOCKED/NOT-RUN不从分母删除；实际独立执行0TC/0AC，尝试次数0。
- P0/P1必测0/42（P0 15、P1 27）；P2/P3=0，可选TC=0。本轮未选TC=空集，选集与未选互斥。
- 冒烟N=6：E2E-TC-review-001、E2E-TC-review-002、E2E-TC-review-003、E2E-TC-review-004、E2E-TC-review-005、E2E-TC-review-006，初始均NOT-RUN；相册出口受控的005/006仅放行本地图片业务批次，不能放行真实相册断言。
- 主去向互斥核对：适用95条断言全部③新执行，工程N/A 2；无②候选/③历史双归类；无去向断言=0。源清单去重AC=74；汇总逐AC=74；TC逐模块小计和=42。
- 可扩测维度：同因失败保留原42TC与结果；新增只追加新编号/断言，不覆盖原例。按计划的失败影响组扩到全参数矩阵，不能从总体移除失败样本。
- 与②结论差异：本稿只接受当前未执行事实；AD016/017及相册真机边界未证实、②PARTIAL不等于③FAIL，也不等于③可放行。
