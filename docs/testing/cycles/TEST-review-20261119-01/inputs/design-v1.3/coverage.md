# 覆盖矩阵：TEST-review-20261119-01（唯一当前稿）

版本 **v1.3**；2026-11-20 Asia/Shanghai；作者③设计席。范围由C-020/D-222指定CR001–015、DQ001及共享依赖core影响；源码198文件快照见[inputs/source-baseline.json](cycles/TEST-review-20261119-01/inputs/source-baseline.json)。范围清单以下逐源列出，不使用上一周期104AC作新分母。

## 源清单与分母

原基线源清单 **74AC/97断言/42TC** 保留；v1.2新增 **16源AC、35断言、6TC（043–048）**，v1.2合计90源AC/132行/48TC；v1.3依据C探索新增 **weight/F-02-AC-19的1源AC/2断言、0TC**，当前 **91源AC（适用89、工程N/A2）、134断言行（适用132、N/A2）、48必需TC**。新增断言含既有AC的扩测参数；每条都有唯一主去向。这里的AC按模块+F+编号去重，A1等保留源编号、不另造REQ。

| 模块 | 源文件（当前基线） | 本次全量AC-ID | 数量 |
|---|---|---|---:|
| project | [F-01-原型优化-暖纸调性与今日总览.md](../requirements/project/requirements/F-01-原型优化-暖纸调性与今日总览.md) | F-01-A1、F-01-A16、F-01-A17、F-01-A21、F-01-A25、F-01-A26、F-01-A27、F-01-A29、F-01-A30、F-01-A35 | 10 |
| expiry | [F-01-首页.md](../requirements/expiry/requirements/F-01-首页.md) | F-01-AC-03 | 1 |
| expiry | [F-04-分类.md](../requirements/expiry/requirements/F-04-分类.md) | F-04-AC-01、F-04-AC-03 | 2 |
| expiry | [F-05-设置.md](../requirements/expiry/requirements/F-05-设置.md) | F-05-AC-11、F-05-AC-12 | 2 |
| expiry | [F-07-数据持久化.md](../requirements/expiry/requirements/F-07-数据持久化.md) | F-07-AC-04、F-07-AC-06、F-07-AC-10、F-07-AC-12、F-07-AC-13、F-07-AC-14 | 6 |
| ledger | [F-01-记账首页与账目列表.md](../requirements/ledger/requirements/F-01-记账首页与账目列表.md) | F-01-AC-09、F-01-AC-10 | 2 |
| ledger | [F-02-手动记一笔.md](../requirements/ledger/requirements/F-02-手动记一笔.md) | F-02-AC-10、F-02-AC-11、F-02-AC-12；新增F-02-AC-13、F-02-AC-20 | 5 |
| todo | [F-03-完成与撤销.md](../requirements/todo/requirements/F-03-完成与撤销.md) | F-03-AC-01、F-03-AC-02、F-03-AC-03、F-03-AC-04、F-03-AC-05、F-03-AC-06、F-03-AC-07、F-03-AC-08、F-03-AC-10、F-03-AC-11、F-03-AC-12 | 11 |
| todo | [F-07-存储与导出.md](../requirements/todo/requirements/F-07-存储与导出.md) | F-07-AC-01、F-07-AC-03、F-07-AC-04、F-07-AC-06、F-07-AC-07、F-07-AC-10、F-07-AC-11、F-07-AC-14；新增F-07-AC-02、F-07-AC-05 | 10 |
| weight | [F-02-手动记一次体重.md](../requirements/weight/requirements/F-02-手动记一次体重.md) | F-02-AC-01、F-02-AC-03、F-02-AC-04、F-02-AC-11、F-02-AC-15、F-02-AC-16、F-02-AC-17、F-02-AC-20、F-02-AC-22、F-02-AC-23；v1.3新增F-02-AC-19 | 11 |
| weight | [F-03-语音记一次体重.md](../requirements/weight/requirements/F-03-语音记一次体重.md) | F-03-AC-03、F-03-AC-19、F-03-AC-20 | 3 |
| kit | [F-02-图片处理内核.md](../requirements/kit/requirements/F-02-图片处理内核.md) | F-02-AC-01、F-02-AC-02、F-02-AC-03、F-02-AC-04、F-02-AC-05、F-02-AC-06 | 6 |
| kit | [F-03-图片工具集.md](../requirements/kit/requirements/F-03-图片工具集.md) | F-03-AC-01、F-03-AC-02、F-03-AC-03、F-03-AC-04、F-03-AC-05 | 5 |
| kit | [F-04-拼图工具集.md](../requirements/kit/requirements/F-04-拼图工具集.md) | F-04-AC-01、F-04-AC-02、F-04-AC-03、F-04-AC-04、F-04-AC-05 | 5 |
| todo | [F-01-录入.md](../requirements/todo/requirements/F-01-录入.md) | 新增F-01-AC-17、F-01-AC-20 | 2 |
| expiry | [F-03-详情.md](../requirements/expiry/requirements/F-03-详情.md) | 新增F-03-AC-03、F-03-AC-04、F-03-AC-05、F-03-AC-06 | 4 |
| expiry | [F-06-提醒.md](../requirements/expiry/requirements/F-06-提醒.md) | 新增F-06-AC-01、F-06-AC-04、F-06-AC-05、F-06-AC-06、F-06-AC-07 | 5 |
| weight | [F-06-记录管理.md](../requirements/weight/requirements/F-06-记录管理.md) | 新增F-06-AC-15 | 1 |

所有未列入本次清单的全项目旧AC及其历史未完成项仍保存在[上一周期归档](history/TEST-project-20261115-01-final-20261119/coverage.md)及原cycle；它们没有被删除或宣布已满足。本轮是本次开发内容的全周期core验收，不重新接管全项目全部需求。图片族仅F02公共管线、F03受影响导出、F04，二维码/拼豆/其他算法未变更；旧L3扫码/随机源/BMI/订阅/后台隐私条款继续留历史去向，不算本周期PASS。

## 全量AC逐必需断言去向及证据映射

本表合并模板“全量去向”和“断言映射”，避免同一断言出现两份主去向。TC列为必需证据组合，涉及多TC须全部完成；test-cases各条“必需贡献”给出实际子场景，不能把复合AC全文在单TC下当作已覆盖；同TC可关联多个AC，但只计一次TC。v1.3消费smoke、round-1-A/B/C的最终更正及独立视觉原件，不覆盖旧attempt。断言行按FAIL优先、明确阻塞次之、普通未跑再后汇总；行内PASS仅表示该断言的必需贡献已有证据，AC还须核所列必需TC全部PASS。BLOCKED/NOT-RUN不等于产品失败。

证据索引（下表短名均相对本cycle，具体attempt见原件）：[S：smoke最终总表](cycles/TEST-review-20261119-01/rounds/smoke/results-mini-20261119-01.md)、[A：round-1-A最终对账](cycles/TEST-review-20261119-01/rounds/round-1/results-mini-a-20261119-01.md)；S-fixture目录为`fixtures/smoke-01/`，A-fixture目录为`fixtures/round-1-a/`。 [B最终结果](cycles/TEST-review-20261119-01/rounds/round-1/results-mini-b-20261119-01.md)及[结构化最终表](cycles/TEST-review-20261119-01/fixtures/round-1-b/final-summary.json)为018–025依据，B-fixture目录为`fixtures/round-1-b/`；[BV原始视觉](cycles/TEST-review-20261119-01/rounds/round-1/visual-judge-b-20261120-01.jsonl)6 PASS/1 FAIL，原生像素与hash provenance已由root核验。 [SV视觉raw](cycles/TEST-review-20261119-01/rounds/smoke/visual-judge-20261119-01.jsonl)业务8判据PASS，另2条通道自验不计业务；[AV视觉raw](cycles/TEST-review-20261119-01/rounds/round-1/visual-judge-a-20261119-01.jsonl)业务6 PASS/2 FAIL。视觉只核其单一可见判据，数据/行为依对应run；不把视觉行数当TC或AC数。

本轮方法为原工程IDE真实入口/元素操作、同对象存储新读及真实canvas文件测量；受控wx读写故障、平台确认/选图/剪贴板/保存出口逐行披露。实际SDK3.18.0，screen375×812/window721，官方CLI0.3.11与既有automator0.13.0/9420；未证明真机相册/真实识别。A末K6 exact、探针解除与198文件一致见[final-check](cycles/TEST-review-20261119-01/fixtures/round-1-a/final-check.json)，root复核见[after-a-source-index-check](cycles/TEST-review-20261119-01/inputs/after-a-source-index-check.json)。B末K6及额外1历史键均exact、198源码无变，探针/maintenance/reloadPending解除、无pending/unknown；见B-final-summary。历史键按原值保留，不声称全存储无历史测试键。

C索引：[C最终results](cycles/TEST-review-20261119-01/rounds/round-1/results-mini-c-20261119-01.md)、[C-final-summary](cycles/TEST-review-20261119-01/fixtures/round-1-c/final-summary.json)，C-fixture均位于`fixtures/round-1-c/`；[CV原始6判](cycles/TEST-review-20261119-01/rounds/round-1/visual-judge-c-20261120-01.jsonl)=4PASS/1FAIL/1inconclusive，[CV05-R1](cycles/TEST-review-20261119-01/rounds/round-1/visual-judge-c-20261120-02.jsonl)=PASS。R1纠正manifest中135斤为原截图实际67.5kg，复用同图判按钮可见，原inconclusive保留。CV01仅判原生确认文案，CV04仅判保存中文字；均不证明原生操作或disabled。

C结束2026-11-20 01:50:42.201+08：K6+额外1历史键exact，198源码无漂移，官方冷刷新overview单页；探针解除、maintenance/reloadPending=false、pending/unknown=0，无真实媒体/业务外发；见[C-final-check](cycles/TEST-review-20261119-01/fixtures/round-1-c/final-check.json)。C031采用`TC031-reconciled-checks.json`按project PRD§9.3与expiry PRD§6.1–6.2独立日期计算，21时点全匹配（20个031快照+029-a7编辑回总览）；原6处把全部未处理物品误当时间充足物品的oracle不匹配保留为测试资产更正，不算产品FAIL。

| AC/必需断言 | 独立可观察预期 | 唯一主去向/TC | ③当前事实 | 验收证据来源/有效性 | AC断言满足/下一步 |
|---|---|---|---|---|---|
| project/F-01-A1/a1 | 冷启动与模块根页返回固定总览；标题可访问，无旧物品TabBar或新增全局设置 | ③本轮新实测：E2E-TC-review-001 | PASS | S/001 attempt2：001-trace、001-final-check、001-restored-cold；冷启/五根页返回/标题与无旧TabBar | 本行满足；TC001 PASS |
| project/F-01-A16/a1 | 四快捷各一次到对应新增，未先去首页/列表，未自动录音，四模块记录均不增加 | ③本轮新实测：E2E-TC-review-001 | PASS | S/001：四快捷真实tap；K6不增，录音start=0/识别0 | 本行满足；TC001 PASS |
| project/F-01-A17/a1 | 四快捷空表/已填未保存取消均回原总览实例及滚动；无业务写入；todo草稿可重开 | ③本轮新实测：E2E-TC-review-028 | PASS | C028-a1八组空/已填真实取消：同原overview pageId/scroll、零写；todo草稿重开保持；TC028-checks | 本行满足；非空weight列表与日期子层分别见下行，不抵销八组正证 |
| project/F-01-A17/a2 | 日期/单位/识别子层返回先关子层，第二次才取消表单 | ③本轮新实测：E2E-TC-review-026、E2E-TC-review-028 | BLOCKED | C026-a3单位sheet真实取消保值；C028-a10/a11三模块识别层及weight语音层先回原表单 | 原生日期picker子层返回仍未证；026原生单位二次确认取消/确认另缺 |
| project/F-01-A17/a3 | 返回后焦点回对应发起快捷，须控件级可观察证据 | ③本轮新实测：E2E-TC-review-030 | BLOCKED | C030四快捷真实返回后、下次点击前查询控件焦点；可读名称/页面不足以校准实际焦点 | 保留AD017；需可校准控件级焦点/读屏证据 |
| project/F-01-A21/a1 | 四新增成功按各模块保存规则返回，总览下次显示已提交数据 | ③本轮新实测：E2E-TC-review-002、E2E-TC-review-003、E2E-TC-review-004、E2E-TC-review-007、E2E-TC-review-031 | FAIL | S002唯一12345分但回overview：ledger-001；S004/A007成功；C031四卡当前数据21时点独立计算匹配 | 003原生日期未完；002落点修复回归；031原生清理确认仍缺，正证不抵销FAIL |
| project/F-01-A21/a2 | 四新增写失败留原表单/内容，无成功提示或虚增，修复故障后只写一条 | ③本轮新实测：E2E-TC-review-010、E2E-TC-review-012、E2E-TC-review-029 | PASS | A010/012真实todo/ledger/expiry首写失败留稿且解除后唯一；C029-a2四可达来源失败留字段/来源、重试唯一 | 原断言四模块贡献齐；TC012原生删除等其他必需参数未完，完整AC仍不满足a1 |
| project/F-01-A25/a1 | 今日10分+20分支出、10000分收入显示¥0.30/¥100.00及3笔；昨天及月筛选不影响 | ③本轮新实测：E2E-TC-review-031 | PASS | C031-reconciled-checks：21时点独立算式全匹配；当日10+20分支出/10000分收入、昨天排除及历史月返回 | 本行满足；TC031仍有真实清理确认缺口 |
| project/F-01-A26/a1 | 今日未完成2/逾期1/无日1/未来1/完成今日1显示2与1；完成今日项后1，撤销后2 | ③本轮新实测：E2E-TC-review-003、E2E-TC-review-031 | PASS | S003今日2→1→2/逾期1；C031-a2/a3实点完成/撤销/取消完成，含无日/未来/完成排除，独立计算全匹配 | 本行满足；不代签003新增日期及031原生确认 |
| project/F-01-A27/a1 | 按业务date与同日createdAt取最近两条；历史晚补记不冒充最新；0条无0体重，1条无差值 | ③本轮新实测：E2E-TC-review-031 | PASS | C031 0/1/多条、同日createdAt排序与a6昨天新增120斤；总览仍取今日67300g，21时点重算匹配 | 本行满足；TC031其余原生确认仍缺 |
| project/F-01-A27/a2 | 克先相减再转单位；编辑/删除后更新，单位立即一致 | ③本轮新实测：E2E-TC-review-029、E2E-TC-review-031 | BLOCKED | C029-a7真实编辑67300g/今天并回总览；C031先减克再转kg/jin、受控删除后重算均匹配 | 真实删除确认链仍缺；保留有效编辑/计算贡献，不将受控确认当原生交互 |
| project/F-01-A29/a1 | 单模块API/集合/记录字段/读取异常时该卡显示读取失败与查看出口，不把坏值显示为0/null；其他卡可用 | ③本轮新实测：E2E-TC-review-009、E2E-TC-review-017 | FAIL | A/017-a2-todo-null-record：todoError=false/0项/还没有待办，raw不变；E2E-BUG-todo-001（Q-TR-002已核销）。其他单源错误卡有正证，AV06 PASS | 修复后回归017；009冷启IO、业务API缺失、Q-TR-001仍缺；不得称已删除原文 |
| project/F-01-A29/a2 | 解除故障后重试/再渲染真实新读并恢复现算，零自动seed/业务写/识别/授权 | ③本轮新实测：E2E-TC-review-009、E2E-TC-review-017 | BLOCKED | A/009-a1四组与a2-ledger：真实retry新读3/零写/零外部恢复；017集合retry与wx API恢复返回PASS；坏记录仅冷换源 | 冷启首读注入/坏记录同页恢复/业务API缺失仍缺；009/017扩测，不能以冷替换代retry |
| project/F-01-A30/a1 | 编辑、删除、完成、取消完成、局部/全清、重置演示后四卡读取当前状态；不覆盖单位/筛选/记录 | ③本轮新实测：E2E-TC-review-015、E2E-TC-review-018、E2E-TC-review-021、E2E-TC-review-029、E2E-TC-review-031 | BLOCKED | A015受控删除；B018/021清空及详情；C029-a7编辑、C031完成/取消完成/受控删清/演示加载移除，21观测时点全匹配 | 客户端已跑贡献保留；真实删除/局部全清确认仍缺，扩参a2–a4独立继续 |
| project/F-01-A35/a1 | 待办/记账/体重设置进入统一中心对应分组；返回原来源状态，不跳expiry | ③本轮新实测：E2E-TC-review-018、E2E-TC-review-028 | PASS | B018-a3三表单真实回栈顶原值；C028-a2三个设置入口到对应分组再返原状态，未跳expiry | 本行满足；关联TC018/028仍有其他必需缺口 |
| expiry/F-01-AC-03/a1 | 非法JSON原文先保全且读回一致，成功恢复显示提示/空态，再次启动不重复提示 | ③本轮新实测：E2E-TC-review-011 | BLOCKED | A/011-a1-recovery-check/second-cold/cleanup-check：坏JSON副本exact、空态、下一用户保存清副本；AV04首次提示PASS | 第二次不重复提示未证；备份写失败/读回失败/重置失败缺启动前注入；正常不代签失败保全 |
| expiry/F-01-AC-03/a2 | 合法JSON但items非数组的旧DoD20“保副本并重置”与当前A29/IF-05“模块错误不覆盖”存在基准冲突；原文必须保留，业务终态待主理人确认适用规则 | ③本轮新实测：E2E-TC-review-011 | BLOCKED | A/011-a1-conflict-observation/preservation：items非数组实际重置、原文副本exact；仅记事实 | Q-TR-001仍需主理人处理适用基准；不由实现选择业务终态 |
| expiry/F-04-AC-01/a1 | 分类全列表/每类物品数、默认三类固定在前且不可改名、自定义新建入口与创建时间倒序正确 | ③本轮新实测：E2E-TC-review-007 | PASS | A/007-a1-categories-before/created、final-check；AV01默认三类无编辑控件PASS | 原行证据满足；007/016原范围PASS保留，新增参数未跑使当前TC门槛待完成 |
| expiry/F-04-AC-01/a2 | 自定义重命名可用；PRD§6.4名称1–10字且同名不得产生重复，跨入口竞争也保持唯一 | ③本轮新实测：E2E-TC-review-016 | PASS | A/016-a1-same/different/rename-check与length-check；第二事件在release前；0/1/10/11边界 | 本行满足；11字符实际被maxlength截为10，不宣称接受11字符 |
| expiry/F-04-AC-03/a1 | 来源物品表单的分类弹层取消/遮罩/适用返回均保草稿及原分类，不创建分类 | ③本轮新实测：E2E-TC-review-007 | PASS | A/007-a1-cancel/mask：字段逐值相同、无类别新增；自绘sheet无独立返回控件 | 适用取消/遮罩均满足；不伪造不适用独立返回分支 |
| expiry/F-04-AC-03/a2 | 创建写失败留分类名称可重试，失败没有新增；重试只建一条 | ③本轮新实测：E2E-TC-review-016 | PASS | A/016-a1-create-check/fail-hook-log：首写失败保名称/0新增，真实重试只1条 | 原行满足；受控wx写失败，非设备介质故障；016新增坏源参数未跑 |
| expiry/F-05-AC-11/a1 | 全清确认明示四模块、共享密钥及不可恢复；取消零写且所有已存数据/临时态保留 | ③本轮新实测：E2E-TC-review-021 | BLOCKED | B021-a1取消K6 exact、临时草稿保留；wx确认参数捕获 | 实际原生文案展示/取消/确认未可操作；不能用参数替代原生交互 |
| expiry/F-05-AC-11/a2 | 失败保全部模块、密钥、损坏副本、草稿/识别/详情；恢复未完如实阻断，不显示已清空 | ③本轮新实测：E2E-TC-review-022、E2E-TC-review-023、E2E-TC-review-024 | BLOCKED | B022有效21故障标签+023四中断/坏日志+024队列/统计/提醒写；五键/副本/草稿/详情保全与第二合法写成立；BV04/05 PASS | 受控处理贡献完整；原生确认仍缺。022a1-unknown错位、024a1-main-fail提前消费已撤回，使用a2/a3 |
| expiry/F-05-AC-12/a1 | 全清成功留设置完成，四模块为空、仅默认分类、weight默认设置、共享密钥及损坏副本清除 | ③本轮新实测：E2E-TC-review-021 | BLOCKED | B021-a1六键全无、四新建空、默认3分类；a3真实weight默认设置且无偷写；BV03 PASS | 受控成功终态有效，原生确认完整链未证 |
| expiry/F-05-AC-12/a2 | 成功后旧详情、草稿、识别结果/迟到回调失效，不能复活业务记录 | ③本轮新实测：E2E-TC-review-019、E2E-TC-review-020、E2E-TC-review-021 | BLOCKED | B021-022-details-summary四模块旧详情成功notFound；020的24清理组合+4新会话+4真实确认回填均有效 | 019成功清后合法旧undo事件未能触发；真实确认缺口保留；020不外推041 |
| expiry/F-07-AC-04/a1 | App备份为紧凑JSON，既有11键加todo共12键，schema与当前库一致，四模块当前数据完整 | ③本轮新实测：E2E-TC-review-008 | PASS | A/008-a2-export-check：合法数值updatedAt、12紧凑键/schema5、四库逐值一致 | 本行满足；a1不规范fixture的同构误判已撤回；a2有效 |
| expiry/F-07-AC-04/a2 | 读库错误/恢复未完拒绝假空备份，显示可恢复出口 | ③本轮新实测：E2E-TC-review-025 | FAIL | B025-a1 todo-null/null-mixed App导出过滤原条仍成功；BV07 FAIL；E2E-BUG-todo-002。主库IO a3/维护态拒导出有效 | App完整性FAIL保留；ledger拒绝为正证，但原按钮有效重试需a3扩测行最小补证 |
| expiry/F-07-AC-06/a1 | 有效主库冷启deviceId保持；损坏恢复沿用prefs的旧deviceId，恢复前后相同 | ③本轮新实测：E2E-TC-review-011 | PASS | A/011-a1-valid-check/recovery-check/cleanup-check：有效库冷启及坏JSON沿prefs旧deviceId均相同 | 本行证据满足；关联必需TC011仍BLOCKED，AC暂不核销 |
| expiry/F-07-AC-10/a1 | 全清成功损坏副本不存在；失败时副本原文仍在，不提前丢失 | ③本轮新实测：E2E-TC-review-021、E2E-TC-review-022 | BLOCKED | B021成功副本不存在；022失败副本exact，20个a1+有效final-unknown a2；同对象新读 | 受控处理有效，原生确认未证；不把无效a1-unknown计入 |
| expiry/F-07-AC-12/a1 | App备份含ledgerEntries与同构todo，不含aiKey/deviceId/defaultTool/内部恢复日志 | ③本轮新实测：E2E-TC-review-008、E2E-TC-review-025 | FAIL | A008合法备份正证保留；B025合法不含key/journal/副本，但todo坏条被过滤后假完整成功；todo-002 | 修复后分别回归合法与坏源；正常正证不能抵销本行FAIL |
| expiry/F-07-AC-13/a1 | 全清取消/失败后模块、密钥、草稿、识别结果及详情引用保持，不显示已清空 | ③本轮新实测：E2E-TC-review-021、E2E-TC-review-022、E2E-TC-review-023 | BLOCKED | B021取消+022失败补偿/详情保留+023真实冷恢复；坏/未知日志保日志且维护，回有效日志真实retry恢复 | 原生确认未证；023首prepare尚未持久日志，不沿早期exists=true误判 |
| expiry/F-07-AC-14/a1 | 全清成功真实空态；旧详情/草稿/识别回调不复活；恢复未知期间不得冒称成功 | ③本轮新实测：E2E-TC-review-019、E2E-TC-review-020、E2E-TC-review-021、E2E-TC-review-023 | BLOCKED | B021空态/旧详情、020受控迟到结果无效、023与022-a2未知结果不冒称成功均有正证 | 019成功清后旧undo触发仍缺；原生确认未证；041真实服务另保BLOCKED |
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
| todo/F-03-AC-11/a2 | 清除已完成/清空后触发旧撤销，目标及后继均不复活，计数一致 | ③本轮新实测：E2E-TC-review-015、E2E-TC-review-019 | BLOCKED | A015旧undo不可达；B019-a2清取消/失败后370/340ms真实撤销有效 | 清成功后旧有效事件仍不可达；a1在7448–7465ms的旧tap无效，不当PASS或FAIL |
| todo/F-03-AC-12/a1 | 完成/撤销/取消完成分别写失败，原条/后继/计数不变，无假成功，重试可用 | ③本轮新实测：E2E-TC-review-013、E2E-TC-review-014 | PASS | A/013完成首写fail与下一合法写；014-a1-undo/uncomplete-*撤销/取消失败均保原条/后继/计数且可重试 | 三失败变体齐备；014整体BLOCKED，AC暂不核销 |
| todo/F-07-AC-01/a1 | 本机3条时设置待办分组显示3条与导出/清空两动作 | ③本轮新实测：E2E-TC-review-008 | PASS | A/008-a1-entry-groups及AV02：设置本机3条、导出/清空两动作 | 本行满足；008 PASS |
| todo/F-07-AC-03/a1 | App备份todo与存储同构且updatedAt不重写，不含识别密钥 | ③本轮新实测：E2E-TC-review-008 | PASS | A/008-a2-export-check：数字updatedAt1795084800123不改，todo信封deepEqual、合成key缺失 | 本行满足；a1 ISO updatedAt/repeat=none夹具结论撤回，不混用 |
| todo/F-07-AC-04/a1 | 清空待办成功只移除todo；其他三模块数据、草稿、识别密钥保持 | ③本轮新实测：E2E-TC-review-018 | BLOCKED | B018-a3成功仅todo键缺，其余5键exact；三原表单真实回栈顶值保留 | 客户端数据贡献有效；原生确认完整交互未证 |
| todo/F-07-AC-06/a1 | 完成一条后重启仍已完成，跨页操作不丢其他合法更新 | ③本轮新实测：E2E-TC-review-003、E2E-TC-review-013 | PASS | S/003-a2-cold-read/done-list；A/013-a1-success/fail-check冷读独立更新均保留 | 贡献齐备；003整体BLOCKED，AC暂不核销 |
| todo/F-07-AC-07/a1 | 新增写失败提示保存失败并保字段，列表无该条，故障解除后可保存 | ③本轮新实测：E2E-TC-review-010 | PASS | A/010-a1-save-check与AV03：失败提示/真实input保稿，无再输入重试仅1条；真缺键新增 | 原行满足；data.form初值不用作真实input证据；010原范围PASS，新增参数待完成 |
| todo/F-07-AC-10/a1 | 局部清空取消/失败保记录、未存草稿、有效撤销/识别状态；成功失效todo且不伤其他模块/密钥 | ③本轮新实测：E2E-TC-review-018、E2E-TC-review-020 | BLOCKED | B018-a3三分支数据/草稿、019-a2取消失败有效undo、020局部24组合中的会话保护均有效；BV01 PASS | 原生确认仍缺；成功旧undo另a3，不用已测取消失败推定成功失效 |
| todo/F-07-AC-10/a2 | 成功后真实返回各原表单、重开todo空新增；草稿不复活 | ③本轮新实测：E2E-TC-review-018 | BLOCKED | B018-a3真实返回weight67.5kg/ledger123.45/expiry名称，todo成功新建空、取消失败草稿恢复；BV02 PASS | 真实原生确认前提未证；已证真实回栈顶贡献保留 |
| todo/F-07-AC-10/a3 | 清后触发旧撤销与迟到识别，原任务和临时结果不复活 | ③本轮新实测：E2E-TC-review-019、E2E-TC-review-020 | BLOCKED | B020受控旧识别清后不回填、新会话正常；019取消失败当前undo有效 | 019清成功旧撤销合法事件尚未实际触发；不以undo=null替代 |
| todo/F-07-AC-11/a1 | 清除已完成确认准确含早于7天的2条；仅删完成，保未完成1及新建草稿A，留合法出口 | ③本轮新实测：E2E-TC-review-015 | BLOCKED | A/015-a1原生prompt 3条含旧2条，AV05 PASS；a2-controlled-check取消全保/确认仅删done并保草稿A | 受控平台confirm/cancel处理有效，真实系统按钮操作未证，不能PASS |
| todo/F-07-AC-14/a1 | 全清成功后待办真实空态，旧草稿、临时识别及撤销引用失效 | ③本轮新实测：E2E-TC-review-019、E2E-TC-review-020、E2E-TC-review-021 | BLOCKED | B021全清后todo空/草稿清，020旧识别无效且新会话正常 | 019成功后旧撤销未证；原生确认仍缺 |
| weight/F-02-AC-01/a1 | 新表数值空、今日、偏好单位，保存禁用；不同会话不残留编辑态 | ③本轮新实测：E2E-TC-review-004、E2E-TC-review-026、E2E-TC-review-029 | PASS | S004新表默认；C026未触碰空表采用新pref，已有值/显式空jin保持；C029编辑后cold新表空/今日/prefkg | 本行满足；026原生确认及029其他缺陷阻止整TC核销 |
| weight/F-02-AC-03/a1 | 67.5公斤保存后新读weightG=67500，onShow往返不改数值与单位 | ③本轮新实测：E2E-TC-review-004、E2E-TC-review-026、E2E-TC-review-027 | PASS | S004 67.5kg=67500g；C026已有kg往返不变且唯一67500g；C027受控候选回填/既有135斤保护后唯一67500g | 本行满足；候选受控录音/响应、零外发，不外推041真实服务 |
| weight/F-02-AC-04/a1 | 135斤保存后新读weightG=67500，精确换算且只保存一次 | ③本轮新实测：E2E-TC-review-004、E2E-TC-review-026 | BLOCKED | S004 135斤=67500g；C026-a2受控二次确认取消后135斤经onShow保留、唯一67500g | 真实原生单位确认取消仍未操作；受控客户端值保护正证保留 |
| weight/F-02-AC-11/a1 | 135斤改公斤弹二次确认并说明135将表示135公斤；取消数值/单位均保留 | ③本轮新实测：E2E-TC-review-026 | BLOCKED | C026-a4原生确认已显示；CV01文案“切到 公斤 后，135 将表示135公斤。确定？”PASS；受控取消保原值 | 可见文案不证明真实取消/确认；原生动作仍需补证 |
| weight/F-02-AC-15/a1 | 首页来源保存回首页，新记录可见计数+1；历史补记不冒充今日 | ③本轮新实测：E2E-TC-review-004、E2E-TC-review-031 | PASS | S004首页来源新增回weight/index且count1→2；C031-a6真实昨天快捷120斤，最新仍今日67300g | 本行满足；历史补记未冒充今日，031原生确认缺口独立保留 |
| weight/F-02-AC-16/a1 | 落盘失败留全部已填内容和来源，提示重试；再次保存仅1条 | ③本轮新实测：E2E-TC-review-029 | PASS | C029-a1编辑与a2四可达新增来源首写失败保输入/来源；解除后真重试各唯一，cold同对象保全 | 本行失败恢复贡献满足；非空list入口受阻另归AC22/a2，不误伤已有正证 |
| weight/F-02-AC-17/a1 | 连点保存仅1条，保存中禁用 | ③本轮新实测：E2E-TC-review-029 | FAIL | C029-a4 saving=true时disabled属性/attribute字符串false；空态正控true；两次实点仅一pending/一条67500g；CV04仅判“保存中”文字PASS | E2E-BUG-weight-003：未禁用；唯一写正证保留，未发现重复落库；修复后最小hold连点回归 |
| weight/F-02-AC-20/a1 | 375×812视口保存按钮可见；无需先滚动即可点击合法保存 | ③本轮新实测：E2E-TC-review-042 | PASS | C042-a1 scroll0/375×812(window721)，按钮rect(131,598)-(359,654)，真点后唯一67500g；CV05-R1原图按钮完整可见PASS | 原CV05因manifest写135斤而画面67.5kg为inconclusive，改卡复用同图R1通过；原判保留，不新增TC/截图 |
| weight/F-02-AC-22/a1 | 列表滚动→新增→语音辅助返回同表单保输入，取消回来源；再新增为空/今日/偏好单位 | ③本轮新实测：E2E-TC-review-028 | FAIL | C028-a4非空24条list滚动500；完整页面控件树/非button节点/实际路由无新增入口；CV03画面未见入口FAIL | E2E-BUG-weight-002；home/空list语音返回与新表默认、stats取消保30日均正证；修复只补非空list链 |
| weight/F-02-AC-22/a2 | 列表来源保存定位新记录；总览来源保存按规则回体重首页 | ③本轮新实测：E2E-TC-review-029 | BLOCKED | C029-a2 overview/home/空list/stats失败恢复与保存各唯一，落点index/index/list/stats；空list新记录可见 | 非空滚动list新增因weight-002无入口未达保存；不把未执行保存标FAIL，不以空list代签 |
| weight/F-02-AC-23/a1 | 语音记录编辑取消零提交；再编辑保存只改该id，source/rawText/createdAt保留且edited=true | ③本轮新实测：E2E-TC-review-029 | PASS | C029-a1语音记录真实编辑取消零提交；失败→下一单位写→重试保原id/source/rawText/createdAt，edited=true、旁记录exact | 合法源编辑本行满足；额外mixed-null编辑因home loadError无目标入口BLOCKED，不能深链替代 |
| weight/F-02-AC-23/a2 | 编辑后按新日期定位，详情按来源返回；新建不残留编辑 | ③本轮新实测：E2E-TC-review-029 | PASS | C029-a1真实昨天→今天快捷编辑，回同id详情/list新日期组；cold新表空/今日/prefkg；a7真回总览同67300g | 本行满足；真实日期快捷有效，不声称任意历史picker已证 |
| weight/F-03-AC-03/a1 | 无key语音入口灰态并标需密钥；点击不申请麦克风、不发识别请求 | ③本轮新实测：E2E-TC-review-026 | PASS | C026-checks与a7：voiceOff=true、record/request=0；CV02原生画面灰色入口及需密钥PASS | 本行满足；026其他原生单位确认仍BLOCKED |
| weight/F-03-AC-19/a1 | 已有135斤、手选昨天及备注，确认67.5公斤/今天/另备注候选后整组原值保留；未触碰空字段可补 | ③本轮新实测：E2E-TC-review-027 | PASS | C027九变体：已有135斤/昨天/手备注保留；未触碰组候选67.5kg/今天/核对编辑备注填入；真保存67500g | 原工程真实控件+受控录音/识别响应，0外发；本行满足 |
| weight/F-03-AC-19/a2 | 显式点当前单位、手动删空备注、显式选今天均保意图；取消选择不产生意图；保存失败/重试/onShow不解除保护 | ③本轮新实测：E2E-TC-review-027 | PASS | C027显式当前jin且数值空、主动删备注、显式今天均保护；真实单位sheet取消不产生意图；失败/重试/onShow保持 | 本行满足；取消选择按真实单位sheet边界，任意系统日期picker不在本行已证范围 |
| weight/F-03-AC-20/a1 | 取消识别/另开会话/清空后旧回调无效不复活；直接保存失败留候选与来源，数据不增，重试只1条 | ③本轮新实测：E2E-TC-review-020、E2E-TC-review-027 | PASS | B020受控清理后旧回调/新会话及真实确认；C027-a4取消在途旧回调不填不写，a3-home失败保review候选/来源、重试唯一67500g | 020+027本轮客户端组合齐；真实录音/服务仍041独立BLOCKED |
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

## v1.2新增断言与主去向（35行）

原97行的编号、预期及TC去向保持原样；以下35行全为新增扩测义务，引用原始需求条款，不伪造源AC。新源AC16个已在源表标记；其中既有AC新增a编号13行，新AC所属22行；源AC数与断言行数并非一一关系，逐行以下表为准。043–048正式编号来源见[design-expansion-2](cycles/TEST-review-20261119-01/dispatch/design-expansion-2.md)。历史PASS只证明原参数；新增行状态单独计，不与原行重复。

| AC/必需断言 | 独立可观察预期 | 唯一主去向/TC | ③当前事实 | 验收证据来源/有效性 | AC断言满足/下一步 |
|---|---|---|---|---|---|
| project/F-01-A29/a3 | 四模块各1坏+1合法记录时不静默删坏条伪零；真空/合法旧字段/合法dueISO空值对照不误伤；同页恢复新读、原文不被只读覆盖 | ③本轮新实测：E2E-TC-review-009、E2E-TC-review-017 | NOT-RUN | v1.2新增必需参数；尚无本轮有效执行 | 按对应TC真实入口执行；不以旧PASS代签 |
| project/F-01-A21/a3 | 四模块坏源下不以新增偷偷覆盖原库；解除读故障后仅新增1条；新增首写失败后下一合法写与冷读保其他对象原值 | ③本轮新实测：E2E-TC-review-002、E2E-TC-review-003、E2E-TC-review-004、E2E-TC-review-007、E2E-TC-review-010、E2E-TC-review-012、E2E-TC-review-029 | NOT-RUN | C029-a5 mixed-null新建失败原文exact→下一单位写exact→重试仅新增68000g、保null/旁记录/cold；a6坏集合拒覆写→授权修正→唯一67500g/cold | 体重004/029新增贡献完成，004当前PASS；ledger002/012、todo003/010、expiry007新增坏源参数仍E，不重复体重已证段 |
| project/F-01-A30/a2 | 坏源恢复后完成/撤销/取消完成/清除已完成，四卡与当前同id新读一致，不潜伏丢其他对象 | ③本轮新实测：E2E-TC-review-013、E2E-TC-review-014、E2E-TC-review-015、E2E-TC-review-019、E2E-TC-review-031 | NOT-RUN | C031-a3坏todo经授权修正后实点完成/撤销/取消完成/受控清已完成，旁记录与cold聚合一致 | 031客户端聚合贡献完成；013/014/015/019各自故障/后继/旧事件扩参仍未完，真实清理确认另缺 |
| project/F-01-A29/a4 | 坏记录存在时真实设置/单位/内部提醒写不得顺带把坏条过滤落盘；解除后只提交该动作允许字段，其余业务对象原文保全 | ③本轮新实测：E2E-TC-review-012、E2E-TC-review-024、E2E-TC-review-026、E2E-TC-review-031、E2E-TC-review-047 | NOT-RUN | C026-a6及C031-a5：null+合法weight真实单位设置kg，weights及其他库原文保全；修正null后cold卡片恢复 | 026/031体重单位贡献完成；012账设置、024坏源特定参数、047提醒内部写仍E；B024普通在途清理不代签 |
| todo/F-03-AC-12/a2 | todo null+合法任务混合参数下完成/撤销/取消完成首次写失败及下一合法写不丢未操作对象、后继与计数不假变 | ③本轮新实测：E2E-TC-review-013、E2E-TC-review-014 | NOT-RUN | v1.2新增必需参数；尚无本轮有效执行 | 按对应TC真实入口执行；不以旧PASS代签 |
| expiry/F-04-AC-03/a3 | 物品含坏记录时分类创建失败/重试与第二合法写不潜伏过滤物品，名称/同名约束及分类唯一性保持 | ③本轮新实测：E2E-TC-review-016 | NOT-RUN | v1.2新增必需参数；尚无本轮有效执行 | 按对应TC真实入口执行；不以旧PASS代签 |
| ledger/F-01-AC-10/a3 | 坏记录与合法账并存时删除合法目标取消/失败不改任何原文，下一设置写仍保坏条与目标；确认成功仅删除目标 | ③本轮新实测：E2E-TC-review-002、E2E-TC-review-012 | BLOCKED | 新混合源参数未跑；S002/A012已证原生确认不可操作 | 先跑受控处理分支；真实确认另补，旧FAIL与受控正证均保留 |
| project/F-01-A30/a3 | 含坏记录源的局部/全清取消失败精确保全；成功只清明示范围，恢复未知不伪成功；其他模块无静默清洗 | ③本轮新实测：E2E-TC-review-018、E2E-TC-review-021、E2E-TC-review-022、E2E-TC-review-023 | BLOCKED | 新增混合坏源参数未跑；B原清理矩阵已跑但不包含该完整组合 | 原生确认仍缺；可继续受控客户端混合源，结果另行记录 |
| todo/F-07-AC-03/a2 | App备份遇整条null或null+合法任务不得过滤后成功；保全原数据或明确拒绝不完整导出 | ③本轮新实测：E2E-TC-review-025 | FAIL | B025-a1-todo-null/null-mixed与a5；BV07 FAIL；E2E-BUG-todo-002 | 旧a1合法导出由008证明；本次坏源反例独立保留 |
| todo/F-07-AC-02/a1 | 本机合法3条经设置→独立导出页→真实复制，捕获JSON含全部3条与同id字段，不含识别密钥 | ③本轮新实测：E2E-TC-review-025 | NOT-RUN | v1.2新增必需参数；尚无本轮有效执行 | 按对应TC真实入口执行；不以旧PASS代签 |
| todo/F-07-AC-05/a1 | 独立合法JSON为存储同构version/tasks/updatedAt另加exportedAt，不重写数据时间或掉存量字段 | ③本轮新实测：E2E-TC-review-025 | NOT-RUN | v1.2新增必需参数；尚无本轮有效执行 | 按对应TC真实入口执行；不以旧PASS代签 |
| todo/F-07-AC-05/a2 | 独立JSON遇null/混合坏条不能输出删减数据还提示复制成功；原本地数据不改 | ③本轮新实测：E2E-TC-review-025 | FAIL | B025-a4-todo-export-mixed：原生隐私自然success后真实copy捕获只剩合法条、toast成功；todo-002 | a2无payload不追认；纯null独立出口和合法3条仍补测，既有FAIL不抹除 |
| expiry/F-07-AC-04/a3 | ledger坏金额/日期拒导出后同页原导出按钮可再触发真实新读；源恢复合法后再点导出得到完整备份，无自动覆写 | ③本轮新实测：E2E-TC-review-025 | NOT-RUN | B025四组clipboard0/raw不变/entryAvailable=true；仅首次失败，hasRetry=false不足判缺陷 | E批最小补证原按钮两次点击与同id源修正；不要求新增专名retry控件，不重复报ledger002 |
| ledger/F-01-AC-09/a2 | 不可解析日期账可在日期未知组找到并经编辑修正；同id恢复合法日期后当前月/历史月聚合正确，不丢合法旁记录 | ③本轮新实测：E2E-TC-review-043 | BLOCKED | A017-a2原件及ledger-002已证明未知日期/校正入口缺失；043修正链尚未执行 | 只阻塞坏日期真实修正链；合法账编辑继续NOT-RUN，不继承整TC FAIL |
| ledger/F-02-AC-11/a2 | 编辑首写失败留字段与来源，原账/旁记录/偏好不改；下一无关合法设置写及冷读不提交失败编辑，真实重试只更新原id | ③本轮新实测：E2E-TC-review-043 | NOT-RUN | v1.2新增必需参数；尚无本轮有效执行 | 按对应TC真实入口执行；不以旧PASS代签 |
| ledger/F-02-AC-13/a1 | 语音账改金额保存保id/source/rawText/createdAt、edited=true，回同id详情与原列表并显示已修改 | ③本轮新实测：E2E-TC-review-043 | NOT-RUN | v1.2新增必需参数；尚无本轮有效执行 | 按对应TC真实入口执行；不以旧PASS代签 |
| ledger/F-02-AC-20/a1 | 当前月与历史月/分类来源编辑取消回原详情不改账，保存回同id详情，返回恢复原筛选并重算，筛选变空仍有出口 | ③本轮新实测：E2E-TC-review-043 | NOT-RUN | v1.2新增必需参数；尚无本轮有效执行 | 按对应TC真实入口执行；不以旧PASS代签 |
| todo/F-01-AC-17/a1 | 独立新草稿A与未完成B隔离；改标题取消不改B，改期保存仅改B且保出身字段，回详情/新tab；新增仍恢复A | ③本轮新实测：E2E-TC-review-044 | BLOCKED | 新TC未跑；同工程003原生日期picker没有可操作选择层 | 标题取消/失败可先跑；改期保存子场景待可靠picker，不以改data补造 |
| todo/F-01-AC-20/a1 | 新建及编辑保存失败保输入无成功，重试唯一/原id；编辑对象消失给提示与可操作列表，不偷偷新建 | ③本轮新实测：E2E-TC-review-010、E2E-TC-review-044 | NOT-RUN | A010合法新增首写失败正证；编辑失败/消失对象贡献尚未跑 | 010只贡献新建，044贡献编辑失败/消失；完整AC须两者及扩参完成 |
| todo/F-01-AC-20/a2 | null+合法待办时编辑合法B不得把null静默丢弃落盘；首次写失败/第二合法写均保原文，恢复合法源后只改B | ③本轮新实测：E2E-TC-review-044 | NOT-RUN | v1.2新增必需参数；尚无本轮有效执行 | 按对应TC真实入口执行；不以旧PASS代签 |
| expiry/F-03-AC-03/a1 | 首页筛选与提醒中心来源编辑取消/保存先回同id详情，再返回原来源/筛选/滚动并重算 | ③本轮新实测：E2E-TC-review-045 | NOT-RUN | v1.2新增必需参数；尚无本轮有效执行 | 按对应TC真实入口执行；不以旧PASS代签 |
| expiry/F-03-AC-03/a2 | 物品编辑写失败保全部输入/原id/来源，偏好影子键不改；下一无关合法写不提交失败编辑，重试仅改目标 | ③本轮新实测：E2E-TC-review-045 | NOT-RUN | v1.2新增必需参数；尚无本轮有效执行 | 按对应TC真实入口执行；不以旧PASS代签 |
| expiry/F-03-AC-06/a1 | 日期无效物品详情显示日期无效及编辑补全入口，无虚构倒计时/详情恢复提醒；真实修正后同id数据正确 | ③本轮新实测：E2E-TC-review-045 | NOT-RUN | v1.2新增必需参数；尚无本轮有效执行 | 按对应TC真实入口执行；不以旧PASS代签 |
| expiry/F-03-AC-04/a1 | 两来源物品删除取消/失败留详情原数据/上下文，无已删除提示；失败后第二合法写与冷读仍保目标/旁记录/偏好 | ③本轮新实测：E2E-TC-review-046 | BLOCKED | 新TC未跑；同工程原生确认路径已知不可操作 | 受控确认后的删除处理可独立跑；真实取消/确认链另补 |
| expiry/F-03-AC-05/a1 | 物品删除成功仅删目标并回原列表/提醒中心；筛选/角标重算，删末条有真实空态和继续入口 | ③本轮新实测：E2E-TC-review-046 | BLOCKED | 新TC未跑；原生确认能力同上 | 先证受控处理/来源，真实系统确认不得由mock代签 |
| project/F-01-A30/a4 | 扩测编辑/删除之后返回总览，同id及旁记录聚合与当前库一致，不残留失败编辑或删除；来源筛选/单位保持 | ③本轮新实测：E2E-TC-review-043、E2E-TC-review-044、E2E-TC-review-045、E2E-TC-review-046、E2E-TC-review-048 | BLOCKED | 扩测043–048尚未执行；坏日期修正/日期picker/原生删除确认分别有依赖缺口 | 各合法可达编辑/受控删除分支先行，完整组仍保缺口 |
| expiry/F-06-AC-01/a1 | 提醒开时铃铛=全局未ack且未handled队列；统计全部=队列+A；换分类不改全局，先别提醒一件角标/队列-1但全部统计不变 | ③本轮新实测：E2E-TC-review-047 | NOT-RUN | v1.2新增必需参数；尚无本轮有效执行 | 按对应TC真实入口执行；不以旧PASS代签 |
| expiry/F-06-AC-01/a2 | 先别提醒/恢复/全部停止分别首次写失败：ackAt/handledAt/列表/角标/偏好回原值，只有失败提示；第二合法写不潜伏，原动作重试才提交且不删物品 | ③本轮新实测：E2E-TC-review-047 | NOT-RUN | v1.2新增必需参数；尚无本轮有效执行 | 按对应TC真实入口执行；不以旧PASS代签 |
| expiry/F-06-AC-04/a1 | 关闭提醒总开关角标0与已关闭空态，统计仍有临期/过期；真实onShow记录档位，重新开启不补发历史提示；切换写失败回滚 | ③本轮新实测：E2E-TC-review-047 | NOT-RUN | v1.2新增必需参数；尚无本轮有效执行 | 按对应TC真实入口执行；不以旧PASS代签 |
| expiry/F-06-AC-05/a1 | 提醒中心滚动→详情→返回保持分区/滚动；编辑或提醒操作后依当前数据重算角标与队列 | ③本轮新实测：E2E-TC-review-047 | NOT-RUN | v1.2新增必需参数；尚无本轮有效执行 | 按对应TC真实入口执行；不以旧PASS代签 |
| expiry/F-06-AC-06/a1 | 全已停止提醒时明确当前无待处理及停止数量，不称所有物品有效；恢复后数量/出口一致 | ③本轮新实测：E2E-TC-review-047 | NOT-RUN | v1.2新增必需参数；尚无本轮有效执行 | 按对应TC真实入口执行；不以旧PASS代签 |
| expiry/F-06-AC-07/a1 | 已停止物品详情无恢复提醒入口；仅提醒中心对应行恢复且不改其他物品 | ③本轮新实测：E2E-TC-review-047 | NOT-RUN | v1.2新增必需参数；尚无本轮有效执行 | 按对应TC真实入口执行；不以旧PASS代签 |
| expiry/F-06-AC-01/a3 | 真实首页onShow触发提醒内部写失败后不得潜伏改变alerted/ackAt/handledAt；下一合法设置写与冷读保业务对象，解除后真实重入只按规则更新 | ③本轮新实测：E2E-TC-review-047 | NOT-RUN | v1.2新增必需参数；尚无本轮有效执行 | 按对应TC真实入口执行；不以旧PASS代签 |
| weight/F-06-AC-15/a1 | 分组末条/全库末条删除取消或失败留详情及同id克值/来源；下一合法设置写与冷读不潜伏删除，目标设置保持 | ③本轮新实测：E2E-TC-review-048 | BLOCKED | 新TC未跑；原生确认已知能力缺口 | 受控处理/同对象新读可先跑，实际系统取消/确认不得假签 |
| weight/F-06-AC-15/a2 | 删除成功回来源相邻行/相邻组或真空态，仍可记一笔；首页/趋势重算，无0体重/伪进度，已存目标仍可管理 | ③本轮新实测：E2E-TC-review-048 | BLOCKED | 新TC未跑；原生确认已知能力缺口 | 同TC独立证数据/路由/目标，原生边界另补 |

## v1.3新增断言与主去向（2行，0新TC）

C探索之后正式纳入，未宣称事前已有正式TC。依据weight F02-B8:66“可选/最多50字/超出截断并提示”、AC19:157“输入60字应停在50字并提示”，并据B11新增/编辑共用表单做一个编辑边界；主PRD≤50与实现拒存不能改写截断预期。探索原件归③本周期实测，既非②采信也非③历史采信。TC029沿原P1/高风险/必需；049仅预留未使用，不纳分母。

| AC/必需断言 | 独立可观察预期 | 唯一主去向/TC | ③当前事实 | 验收证据来源/有效性 | AC断言满足/下一步 |
| weight/F-02-AC-19/a1 | 新增备注50字可接受；输入51/60字停在50字并提示，不改变数值/单位/日期；同表单编辑也遵守上限 | ③本轮新实测：E2E-TC-review-029 | FAIL | C探索EXP-C-11-note-50-after表单50字/canSave=true；EXP-C-12-note-51-after保51字/禁保存；EXP-C-note60-confirm-check保60中文/maxlength140/最多50字/禁保存/0记录 | E2E-BUG-weight-004；截断义务失败，禁保存及零落库正证保留；50字尚无实际保存证，编辑边界尚未跑 |
| weight/F-02-AC-19/a2 | 用户将备注删空或改至50字后清除长度错误并可保存；新增唯一且冷读备注同值；编辑保存仅改同id备注并保其他字段，取消零提交 | ③本轮新实测：E2E-TC-review-029 | NOT-RUN | C现有50字canSave正控不等于保存/冷读；51/60字不截断后未执行用户删改恢复链 | E最小补0/50实际保存与冷读、超长后删改恢复、一个同id编辑60字边界及取消/合法保存；不自动扩语音全组合 |

## ②采信与③历史证据（独立计数）

②采信候选 **0条断言/0个AC**；批准0。当前48TC全部选中且必需，故不能同时放入采信候选。开发A1/A2/A3/B记录和recheck-4-testing仅提供风险、失败边界、原编号线索；工程1002/1002不构成功能证据。尚未逐条回原run核全套版本/断言双向映射，因此不批准任何历史PASS。以后若新增未选低风险断言，必须先核原件且证明当前无影响，记录审批人/日期；不能减去本轮P0/P1。

③历史有效证据 **0条断言/0个AC**；旧104AC及旧PASS只保留为真实来源的历史事实。本轮源码/存储/清空共享依赖改变，未有无影响审核支持引用；不得将旧③标为②采信。

来源审查记录：②`reviews/DEV-review-20261117-01/recheck-4-testing.md` 已定向读取；它指出原TC016-R4-02/03/04在settings只读取旧表单对象，未回栈顶；本轮018要求真实返回新读。原05c仅undo=null，未触发清后旧引用；本轮019保留必测。原06b无key无请求；本轮041保留BLOCKED。以上映射是**缺口追溯，不是采信候选**；不产生②采信计数。

## AC汇总

| AC-ID | 必需断言数 | ③必测通过 | AC结论 | 未完成去向 |
|---|---:|---|---|---|
| expiry/F-01-AC-03 | 2 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-011 |
| expiry/F-03-AC-03 | 2 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-045 |
| expiry/F-03-AC-04 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-046 |
| expiry/F-03-AC-05 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-046 |
| expiry/F-03-AC-06 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-045 |
| expiry/F-04-AC-01 | 2 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-007、E2E-TC-review-016 |
| expiry/F-04-AC-03 | 3 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-007、E2E-TC-review-016 |
| expiry/F-05-AC-11 | 2 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-021、E2E-TC-review-022、E2E-TC-review-023、E2E-TC-review-024 |
| expiry/F-05-AC-12 | 2 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-019、E2E-TC-review-021 |
| expiry/F-06-AC-01 | 3 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-047 |
| expiry/F-06-AC-04 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-047 |
| expiry/F-06-AC-05 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-047 |
| expiry/F-06-AC-06 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-047 |
| expiry/F-06-AC-07 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-047 |
| expiry/F-07-AC-04 | 3 | 否；必需断言FAIL | 不满足 | E2E-TC-review-008、E2E-TC-review-025；原FAIL与未完参数保留 |
| expiry/F-07-AC-06 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-011 |
| expiry/F-07-AC-10 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-021、E2E-TC-review-022 |
| expiry/F-07-AC-12 | 1 | 否；必需断言FAIL | 不满足 | E2E-TC-review-008、E2E-TC-review-025；原FAIL与未完参数保留 |
| expiry/F-07-AC-13 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-021、E2E-TC-review-022、E2E-TC-review-023 |
| expiry/F-07-AC-14 | 2 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-019、E2E-TC-review-021、E2E-TC-review-023、E2E-TC-review-041 |
| kit/F-02-AC-01 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-038 |
| kit/F-02-AC-02 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-005 |
| kit/F-02-AC-03 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-032 |
| kit/F-02-AC-04 | 2 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-036、E2E-TC-review-040 |
| kit/F-02-AC-05 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-037 |
| kit/F-02-AC-06 | 1 | N/A | 有据N/A | ②L1/单测工程责任 |
| kit/F-03-AC-01 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-005、E2E-TC-review-032、E2E-TC-review-033 |
| kit/F-03-AC-02 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-032 |
| kit/F-03-AC-03 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-039 |
| kit/F-03-AC-04 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-039 |
| kit/F-03-AC-05 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-038、E2E-TC-review-039 |
| kit/F-04-AC-01 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-035 |
| kit/F-04-AC-02 | 2 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-035、E2E-TC-review-040 |
| kit/F-04-AC-03 | 2 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-006、E2E-TC-review-034 |
| kit/F-04-AC-04 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-034 |
| kit/F-04-AC-05 | 1 | N/A | 有据N/A | ②L1/单测工程责任 |
| ledger/F-01-AC-09 | 2 | 否；必需断言FAIL | 不满足 | E2E-TC-review-009、E2E-TC-review-017、E2E-TC-review-043；原FAIL与未完参数保留 |
| ledger/F-01-AC-10 | 3 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-002、E2E-TC-review-012 |
| ledger/F-02-AC-10 | 1 | 否；必需断言FAIL | 不满足 | E2E-TC-review-002；原FAIL与未完参数保留 |
| ledger/F-02-AC-11 | 2 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-012、E2E-TC-review-043 |
| ledger/F-02-AC-12 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-012 |
| ledger/F-02-AC-13 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-043 |
| ledger/F-02-AC-20 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-043 |
| project/F-01-A1 | 1 | 是；全部断言及当前必需TC通过 | 满足 | 本轮原件可追溯；未外推 |
| project/F-01-A16 | 1 | 是；全部断言及当前必需TC通过 | 满足 | 本轮原件可追溯；未外推 |
| project/F-01-A17 | 3 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-026、E2E-TC-review-028、E2E-TC-review-030 |
| project/F-01-A21 | 3 | 否；必需断言FAIL | 不满足 | E2E-TC-review-002、E2E-TC-review-003、E2E-TC-review-004、E2E-TC-review-007、E2E-TC-review-010、E2E-TC-review-012、E2E-TC-review-029、E2E-TC-review-031；原FAIL与未完参数保留 |
| project/F-01-A25 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-031 |
| project/F-01-A26 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-003、E2E-TC-review-031 |
| project/F-01-A27 | 2 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-029、E2E-TC-review-031 |
| project/F-01-A29 | 4 | 否；必需断言FAIL | 不满足 | E2E-TC-review-009、E2E-TC-review-012、E2E-TC-review-017、E2E-TC-review-024、E2E-TC-review-026、E2E-TC-review-031、E2E-TC-review-047；原FAIL与未完参数保留 |
| project/F-01-A30 | 4 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-013、E2E-TC-review-014、E2E-TC-review-015、E2E-TC-review-018、E2E-TC-review-019、E2E-TC-review-021、E2E-TC-review-022、E2E-TC-review-023、E2E-TC-review-029、E2E-TC-review-031、E2E-TC-review-043、E2E-TC-review-044、E2E-TC-review-045、E2E-TC-review-046、E2E-TC-review-048 |
| project/F-01-A35 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-018、E2E-TC-review-028 |
| todo/F-01-AC-17 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-044 |
| todo/F-01-AC-20 | 2 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-010、E2E-TC-review-044 |
| todo/F-03-AC-01 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-003、E2E-TC-review-013 |
| todo/F-03-AC-02 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-003、E2E-TC-review-014 |
| todo/F-03-AC-03 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-014 |
| todo/F-03-AC-04 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-014 |
| todo/F-03-AC-05 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-014 |
| todo/F-03-AC-06 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-014 |
| todo/F-03-AC-07 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-003 |
| todo/F-03-AC-08 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-014 |
| todo/F-03-AC-10 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-014 |
| todo/F-03-AC-11 | 2 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-013、E2E-TC-review-014、E2E-TC-review-015、E2E-TC-review-019 |
| todo/F-03-AC-12 | 2 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-013、E2E-TC-review-014 |
| todo/F-07-AC-01 | 1 | 是；全部断言及当前必需TC通过 | 满足 | 本轮原件可追溯；未外推 |
| todo/F-07-AC-02 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-025 |
| todo/F-07-AC-03 | 2 | 否；必需断言FAIL | 不满足 | E2E-TC-review-008、E2E-TC-review-025；原FAIL与未完参数保留 |
| todo/F-07-AC-04 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-018 |
| todo/F-07-AC-05 | 2 | 否；必需断言FAIL | 不满足 | E2E-TC-review-025；原FAIL与未完参数保留 |
| todo/F-07-AC-06 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-003、E2E-TC-review-013 |
| todo/F-07-AC-07 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-010 |
| todo/F-07-AC-10 | 4 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-018、E2E-TC-review-019、E2E-TC-review-041 |
| todo/F-07-AC-11 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-015 |
| todo/F-07-AC-14 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-019、E2E-TC-review-021 |
| weight/F-02-AC-01 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-026、E2E-TC-review-029 |
| weight/F-02-AC-03 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-026 |
| weight/F-02-AC-04 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-026 |
| weight/F-02-AC-11 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-026 |
| weight/F-02-AC-15 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-031 |
| weight/F-02-AC-16 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-029 |
| weight/F-02-AC-17 | 1 | 否；必需断言FAIL | 不满足 | E2E-TC-review-029；原FAIL与未完参数保留 |
| weight/F-02-AC-19 | 2 | 否；必需断言FAIL | 不满足 | E2E-TC-review-029；原FAIL与未完参数保留 |
| weight/F-02-AC-20 | 1 | 是；全部断言及当前必需TC通过 | 满足 | 本轮原件可追溯；未外推 |
| weight/F-02-AC-22 | 2 | 否；必需断言FAIL | 不满足 | E2E-TC-review-028、E2E-TC-review-029；原FAIL与未完参数保留 |
| weight/F-02-AC-23 | 2 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-029 |
| weight/F-03-AC-03 | 1 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-026 |
| weight/F-03-AC-19 | 2 | 是；全部断言及当前必需TC通过 | 满足 | 本轮原件可追溯；未外推 |
| weight/F-03-AC-20 | 1 | 是；全部断言及当前必需TC通过 | 满足 | 本轮原件可追溯；未外推 |
| weight/F-06-AC-15 | 2 | 否；仍有缺口或新增参数未跑 | 待验证 | E2E-TC-review-048 |

## ③唯一TC选集与五态核销

历史分层：smoke+A+B原42检查点为8 PASS/3 FAIL/17 BLOCKED/14 NOT-RUN；v1.2扩测后48门槛为3/3/21/21，原件冻结于[design-v1.2](cycles/TEST-review-20261119-01/inputs/design-v1.2/coverage.md)，不覆盖原结果。C原执行表1PASS/2FAIL/5BLOCKED，CV05-R1解除042唯一视觉缺口后为2PASS/2FAIL/4BLOCKED；原42执行事实现为**10 PASS/5 FAIL/19 BLOCKED/8 NOT-RUN**。

**v1.3当前验收门槛：48TC=6 PASS/5 FAIL/23 BLOCKED/14 NOT-RUN/N/A0。** root输入为5/5/23/15；专业复核C029-a5/a6实际run可核销004的A21/a3体重新增贡献，故004由NOT-RUN→PASS（差量+1PASS/-1NOT-RUN），不是004另跑或历史采信。007/010/013/016原范围PASS仍保留，新增参数未跑使当前NOT-RUN。原42当前扩测门槛为6/5/19/12；新增043–048仍0/0/4/2、尚未实跑。043坏日期修正、044改期picker、046/048真实确认仅阻塞对应参数，合法编辑/受控处理可先行。FAIL优先，关联正证与未完参数均留。

| 模块责任归属 | 唯一TC集合 | 小计 |
|---|---|---:|
| project | E2E-TC-review-001、E2E-TC-review-017、E2E-TC-review-028、E2E-TC-review-030、E2E-TC-review-031 | 5 |
| ledger | E2E-TC-review-002、E2E-TC-review-012、E2E-TC-review-043 | 3 |
| todo | E2E-TC-review-003、E2E-TC-review-010、E2E-TC-review-013、E2E-TC-review-014、E2E-TC-review-015、E2E-TC-review-019、E2E-TC-review-044 | 7 |
| weight | E2E-TC-review-004、E2E-TC-review-026、E2E-TC-review-027、E2E-TC-review-029、E2E-TC-review-042、E2E-TC-review-048 | 6 |
| kit | E2E-TC-review-005、E2E-TC-review-006、E2E-TC-review-032、E2E-TC-review-033、E2E-TC-review-034、E2E-TC-review-035、E2E-TC-review-036、E2E-TC-review-037、E2E-TC-review-038、E2E-TC-review-039、E2E-TC-review-040 | 11 |
| expiry | E2E-TC-review-007、E2E-TC-review-016、E2E-TC-review-045、E2E-TC-review-046、E2E-TC-review-047 | 5 |
| shared | E2E-TC-review-008、E2E-TC-review-009、E2E-TC-review-011、E2E-TC-review-018、E2E-TC-review-020、E2E-TC-review-021、E2E-TC-review-022、E2E-TC-review-023、E2E-TC-review-024、E2E-TC-review-025、E2E-TC-review-041 | 11 |

- 全选48/48：P0=15，P1=33；可选/未选0。原42/74/97，v1.2为48/90/132，v1.3只增1源AC/2行；原132行ID/预期/TC去向逐行与冻结稿完全一致。
- 134断言行：PASS 40 / FAIL 11 / BLOCKED 45 / NOT-RUN 36 / N/A 2；适用132。行级部分正证不等于整行或TC核销。
- 91源AC：满足 6 / 不满足 11 / 待验证 72 / 有据N/A 2；89适用AC去向完整。当前必需TC其他缺口仍使对应AC保守待验证。
- 原范围已实际尝试33个唯一TC（smoke6+A11+B8+C8），040只有外部条件阻塞而无业务执行，D032–039未跑；043–048未跑。重试/视觉R1/探索变体不另计TC。
- 原始冒烟尚未整体通过；B020/C027仅受控客户端PASS，041仍BLOCKED。B探索924054ms/21轮；C探索600794ms/28变体，确认weight-004；D探索10分钟仍NOT-RUN。
- ②采信0、③历史有效0；全部132适用断言归③本轮新实测。C探索本轮证据在v1.3正式映射，不混作旧周期证据；同一TC不重复计数。

## 失败扩测与需求核销（沿v1.1触发，v1.2正式执行）

原计划F-read/commit的“任一假空/假零即扩四模块新建/编辑/删除、设置偏好、提醒内部写/备份”已被触发，不能只复测009/017。触发源新增[todo-002](bugs/E2E-BUG-todo-002.md)（App/独立导出均假完整成功）；原触发源：[ledger-002](bugs/E2E-BUG-ledger-002.md)、[ledger-003](bugs/E2E-BUG-ledger-003.md)、[todo-001](bugs/E2E-BUG-todo-001.md)；保存落点另由[ledger-001](bugs/E2E-BUG-ledger-001.md)触发来源/返回复核。以下是必需扩测去向，未跑不消失；当前无②采信或③历史有效引用可撤销。

| 影响面 | 原42内去向/下一检查点 | 固定扩测参数、可观察结果与依赖 |
|---|---|---|
| 四模块读取/坏字段/真实恢复 | 009、017；已有FAIL及未完成支保留 | 逐模块单坏记录/坏集合/API缺失；再混合1坏+1合法，不能静默过滤坏条并伪称全有效；其他3模块不受损、raw零写。ledger日期not-a-date/2026-02-30与合法历史日期/真空正控；金额bad与1分/12345分正控，数字字符串可计算不直接认同坏值。todo整条null对合法task且dueISO=null/空串、真正tasks=[]；后两种合法空日期/空集合不得误伤。记录同页重试与冷换源分开，009启动首读注入依赖仍保留。 |
| 四模块新增及后续写不潜伏 | 002、003、004、007、010、012、029；必要时复跑，不覆盖原结果 | C029-a5/a6已核体重004/029新增保护，E无需重复；ledger002/012、todo003/010、expiry007仍需坏源→恢复新建与首写失败→第二合法写/cold保其他id。无入口记受阻，不调用handler；010原PASS不覆盖null新参数。 |
| todo状态事务/类别写 | 013、014、015、016、019 | 读恢复后完成/撤销/取消完成及删除生成后继、清除已完成、分类改名；核每个id和独立新草稿。已有正证保留，null混合数据新增参数未跑。不得用undo=null代清后旧事件验证。 |
| 删除/清空与维护恢复 | 002、012、015、018、019、021、022、023，单对象动作见043/046/048 | 原生确认保独立边界；原坏文快照+新读，失败不覆写、成功清理明示范围。清理恢复期间不得假空/假成功；五键与副本/日志按原矩阵，不能因显示缺陷把破坏性清空当修复。 |
| 设置偏好/内部提醒写/密钥与队列 | 012、024、026、029、031，提醒动作见047 | C026-a6/C031-a5体重单位坏源写已完成；E余012账设置、024坏源特定参数、047提醒内部写。解除后仅改允许字段，其余对象原文保全；B024正常在途清理不替代坏记录并存参数。 |
| 备份完整性与敏感信息 | 025 B已FAIL及E最小补证，008合法备份正控保留 | 增加ledger坏金额/坏日期及todo null/混合记录；可恢复的数据须完整保留，不可输出过滤后的假空成功备份；如拒绝导出须明确错误与可操作出口。与维护恢复日志组合，敏感项不出备份。原文同对象前后新读。 |
| 聚合/编辑删除后重新计算及落点 | 028、029、031；ledger001原复现002 | 各模块新增成功/取消、来源返回及编辑删除后聚合；当前月/历史月分清、同id定位；004/007已过贡献保留；C031的21时点独立重算已完成，真实确认缺口仍保留。来源补充见043–048。 |

v1.1的4候选组已由root拆为正式043–048，当前已纳48TC与上述新增源AC/断言；不再是待编号候选。逐条真实步骤/参数/角色/清理见test-cases对应编号。043合法账编辑、044标题编辑/失败、045自绘日历编辑、047行内提醒动作可独立执行；043坏日期修正、044原生改期、046/048原生确认保具体依赖。新增用例依赖不扩大为所有合法分支BLOCKED。

**Q-TR-002已核为明确实现违约**，root正式登记E2E-BUG-todo-001（P2/open），映射既有project/F-01-A29/a1与TC017，不重复计TC。依据project/prd.md:128禁止无效记录被静默排除后伪零；todo/F07:50/66/94–102/137分别要求迁移不丢数据、允许的是dueISO=null/空字符串、task必需字段、坏存储错误出口。D214（decisions.md:309）冻结信封及时间语义，没有整条task=null过滤许可。

旧迁移已定向回原件：development/project/history/DEV-review-20261117-01-before/data-model-v1.1.md:124–134的M9为合法三条待办备份，M10区分读错与合法空；development/project/tests/DEV-project-20261113-01/qa-batch0/qa-rerun-M1-M11.txt及同目录qa-verify-export-contract.js:143–172只有坏JSON、未知版本、缺键合法空，没有null条目许可。此核查仅排除所谓旧约定，不采信旧PASS。运行反例为A-fixture `TC017-a2-todo-null-record-{fixture,seed-read,overview,module,check}.json`：总览todoError=false/0项/还没有待办，模块loadError=false/empty=true，main/todo raw均未改；仅确认伪空，未声称数据已物理删除。

Q-TR-001仍BLOCKED：items非数组应重置还是单卡错误的相反基准未裁决。该争议不阻塞非法JSON正常保全、deviceId、B批独立清理/备份支；相关终态不得自行选择。v1.3已消费smoke+A+B+C；D及E新增用例尚未执行，后续仅续未完参数。

## TC025 ledger恢复出口观察与E批最小补证

当前为**证据不足的观察，不新增BUG、不记恢复出口PASS**。expiry F07:176要求读取损坏不能伪造空数组并提示失败/重试，没有要求独立名为retry的控件。B四组ledger坏金额/日期及mixed的check均为entryAvailable=true、clipboard0、原文不变、toast“导出失败，请重试”；只记录首次点击，hasRetry=false不能证明原导出按钮不能重试。a1-after的导出按钮文案仍存在；有效重试必须再经真实点击与新读证明。

E批在同一设置页：①坏源首次拒绝后再点原导出按钮，核新读取计数、仍拒绝且无副作用；②授权将同id合成源修正为合法数据（布景，不声称用户修复操作）后不刷新页面，再点该按钮，核完整payload/成功提示/原id；③坏日期用户自身修正链由043处理，已知入口缺失归ledger002，不重复登记。若重点击确实不读/解除后仍不可导出，再将真实反例给root定性。该观察不阻塞C/D。

B025独立todo出口新增F07-AC02/05追溯：a4 mixed有效产物证明AC05/a2 FAIL；a2无payload不能追认。合法3条独立复制及同构仍NOT-RUN，在E补证，不用App合法备份代签。App损坏源另增原F07-AC03/a2 FAIL，原008合法证据不变。

## C剩余参数交E（不重跑已完整贡献）

- 026原生单位二次确认实际取消/确认、028原生日期子层返回、030校准控件焦点、041合法key/真实设备录音/明确付费预算仍BLOCKED；8请求仅建议上限，不代表完整预算授权。CV01/06与CV02已解决可见文案/单位选中/无key灰态，不再挂视觉待判。
- 028非空列表新增缺入口（weight-002）修复后补滚动→新增→语音辅助→取消/再新建；029续同来源保存定位。原四快捷八取消、三个设置组、home/空list/stats正证保留。029的mixed-null编辑在home loadError无目标入口仍BLOCKED，不以深链或合法源编辑代签。
- 029 weight-003修复仅回归hold期间disabled及唯一写；weight-004当前AC19/a1 FAIL、a2 NOT-RUN，E做下述0/50保存、超长删改恢复及一个编辑边界。既有合法编辑/元字段/来源/后写保护无需全批重跑；尚未证的原生任意日期picker边界仅按原需求必要范围补。
- 031坏源恢复聚合与单位写贡献已完成；A30/a2中013/014/015/019各自故障/后继/旧事件参数仍续E，原生删除/清除/局部全清确认未解除。007/010/013/016新增坏源参数继续NOT-RUN；A21/a3仅体重部分完成。
- 025 ledger同页原按钮再次新读/修正同id源后完整导出，以及合法3条todo独立导出仍E；043–048按原固定参数执行，保留坏日期/picker/原生确认具体依赖。D032–039及D探索尚未跑，040真实相册继续BLOCKED。
