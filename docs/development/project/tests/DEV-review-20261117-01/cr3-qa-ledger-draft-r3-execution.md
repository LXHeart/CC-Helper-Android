# DEV-review-20261117-01 · AD016 新增记账草稿补验 R3 执行记录

日期/执行人：2026-11-19，Asia/Shanghai，QA「测得全」；阶段：CR 修复补验  
run-id：AD016-R3；fix_attempt_id：CR3-FIX；AC / TC：A2、TC-review-006，仅补原生未保存记账新增页草稿。  
预期：T-review-001.md §3 A2 与 reviews/DEV-review-20261117-01/recheck-3-testing.md 的 AD016 / 原 R-testing-003；预期沿用原契约，没有更改。  
代码基线：cr3-recheck-baseline.json，530 项，aggregate SHA-256 为 3c1390ec034bcdbdbe73c7b2529c290ca7685d47569c42827caeaeea6fb46aca。本次没有生产代码改动。隔离副本 198 个业务文件按 CR3 基线核对，仅有存储键与工作目录前缀的 4 处预期隔离差异，详见 cr3-qa-ledger-draft-r3-storage-audit.md 和 cr3-qa-ledger-draft-r3-isolation.json。  
运行环境：微信开发者工具官方 wechatide CLI skill-call 0.3.11；Codex 客户端；隔离项目 /private/tmp/cc-helper-ad016-r3-10_kehja；新运行窗口 8501（s2）；基础库 3.18.0；AppID 与隔离项目配置相符。未获取独立 bundle 哈希或编译完成回执；业务证据来自当前隔离副本真实模拟器事件。refresh 仅用于释放测试钩子并恢复干净实例。  
模拟器数据：无后端业务账号；仅本地合成记录。测试前六键存在状态为主库/偏好存在、AI 密钥/待办/损坏副本/恢复日志缺失。六键原始值保存在项目隔离目录内权限 0600 的私有快照中，未放入普通日志或此报告。因无 AI 密钥才会显示待测“去设置”入口。本次只证实初始不存在的密钥键没有被意外创建；已有非空密钥及其他模块草稿的证据沿用既有原件，不称为本轮重跑。

## AC、平台风险与结果回链

| AC-ID / P-ID | TC-ID | 要求的方法/环境 | 实际方法/环境 | 步骤、预期与实际 | 证据 | 结果 / 限制 |
|---|---|---|---|---|---|---|
| ledger F-01-AC-10；expiry F-05-AC-11/12、F-07-AC-13/14；todo F-07-AC-04/10/14 | TC016-R3-01，运行和存储基线 | 使用独立隔离模拟器；先读六键存在位和值、独立重读再保存私有快照；确定启动副作用已结束 | runtime_info / automation_evaluate 对窗口路径、页栈、SDK、可写态、维护态、六键和隔离前缀作真实运行时读取；读取结果再从原实例复读并与磁盘快照比较 | 实际位于隔离副本的 overview，SDK 3.18.0、AppID 相符、可写且无维护/重载；六键逐项 6/6 与独立新读及磁盘快照全等 | runtime-frozen.jsonl 行 1；storage-audit.md、isolation.json | **PASS**；不推及同 AppID 其他 IDE 窗口 |
| 同上 | TC016-R3-02，未保存新增草稿真实入口 | 总览新增入口→输入 123.45→“去设置”→待办分组；记录当前页、栈内原对象、真实输入值和持久账目 | 真实 tap/input/query 元素动作，读取小程序运行页栈及输入控件 value | .q-ledger 真实点击打开 ledger/add pageId 13；真实输入 123.45；editing=false、无 editingId、实例金额与 data.amount 均为 123.45。由真实 .quick-note-go 进入 settings，点 todo 分组。pageId 13 原对象仍在栈内；待办数为 1；主库唯一账目为旧合成记录 980 分 | runtime-frozen.jsonl 行 2–21；行 23–32；截图 cancel-return.png | **PASS**；没有深链绕过原生入口 |
| 同上 | TC016-R3-03，取消 | 实际触发系统确认框并点击取消；核回调、零存储变化和同表单返回 | 模拟器显示系统确认弹窗；经窗口标识/前台进程和辅助功能 hit-owner 校验后使用桌面鼠标事件；再从 CLI 同对象读状态 | 文案实际显示只清待办及 1 条记录；回调 confirm=false/cancel=true；删除尝试数 0；六键与测试夹具全等；真实返回后栈中同一 pageId 13、同一对象、未编辑、输入和实例金额仍为 123.45；主库仍只有 980 分旧账目 | runtime-frozen.jsonl 行 19–26；desktop.log；cancel-modal.png、cancel-return.png | **PASS**；弹窗与回页截图已读取 |
| 同上 | TC016-R3-04，确认后删除失败 | 实际确认一次；对隔离待办键仅注入一次删除失败；核提示、待办仍存且草稿回流 | 模拟器系统弹窗实际点击确认；wx.removeStorage 的故障钩子按随机隔离 todo 键精确匹配、一次性触发；其余调用透传；确认后新读 | 回调 confirm=true/cancel=false；仅 todo 键命中一次注入 fail；页面显示“清空待办失败，请重试”；待办仍有原样本；六键状态和值未变化；返回原新增表单 pageId 13 后金额仍为 123.45，无新增账目 | runtime-frozen.jsonl 行 27–39；desktop.log；fail-modal.png、fail-result.png、fail-return.png | **PASS**；失败来自受控模拟器边界，非平台介质故障 |
| 同上 | TC016-R3-05，再次确认成功 | 从真实设置入口再次确认；验证只删除待办且其他键与原表单保留 | 再次真实页面 tap / 系统弹窗点击；一次性故障已消费，wx.removeStorage 透传；读取设置刷新结果、六键及原对象 | 回调确认为 true；模拟器实际成功删除 todo 键；待办变为 0；与确认前相比仅 todo 键缺失，主库旧账目 980 分保留，偏好、AI 键的原缺失位、损坏副本、恢复日志均不变；返回同一 pageId 13 与金额 123.45 | runtime-frozen.jsonl 行 40–48；desktop.log；success-modal.png、success-result.png、success-return.png | **PASS**；既有非空 AI 密钥保留沿用此前原件，不归为本轮新测 |
| 同上 | TC016-R3-06，原值恢复与现场释放 | 按快照恢复并逐项读回；释放观察/故障注入、干净重载后检查 | 只对本隔离项目同步恢复六键，执行 simulator_refresh 后检查 currentPage 和恢复态 | 刷新前按快照恢复 6/6 原存在位和值；刷新后总览单页、探针不存在、无挂起任务、维护态 false、可写且 loadError=false | runtime-frozen.jsonl 行 49–54；私有快照仍在隔离项目目录 | **PASS**；首次刷新后的释放读取超时保留于行 52；随后重读 page 与 release 得到完整有效状态 |
| expiry OF-01；expiry OF-02 | TC016-R3-07，平台风险适用性 | 对适用官方 storage API 风险分别记录覆盖范围 | 正常清除在开发者工具模拟器透传调用；删除失败使用受控一次性回调；测试数据为小型本地合成值 | OF-01 所述 setStorage 异步失败不在本次删除路径；实际模拟器成功 remove 有运行证据，remove 失败仅受控注入。OF-02 是容量边界，本次只有少量数据且无容量压力动作 | 本表、runtime-frozen.jsonl 行 34–45；模块台账 expiry/platform-risks.md | OF-01 仅适用边界；OF-02 对本小型删除流程 **N/A**（QA，依据本用例无大对象写入，限此用例），不代表整周期风险关闭。真机行为仍未由此验证 |

三条清理分支及六项步骤全部 **PASS**。本补验精确覆盖原 review 指出的缺口：原生新增记账页未保存的 123.45 草稿经过应用设置待办组的取消、确认删除失败、确认删除成功，再返回到同一页实例。没有重复执行账目详情删除、全量清空或其它历史覆盖项。未在 R3 重新布置 weight/expiry 草稿或非空 AI 密钥；相关既有运行证据见 cr3-qa-native.md、qa-a2-record.md，原版本有效性须按各自报告引用。此结论不外推真机、真实授权、完整 A2 或全项目验收。

## 改动覆盖与方法说明

| QA 文件/行为 | TC / 预期依据 | 运行结果 | 缺口 |
|---|---|---|---|
| cr3-qa-ledger-draft-r3-run.py | 六键快照、合成 fixture、状态回链 | Python AST 语法检查通过；本地脚本逐步调用官方 CLI 并保存完整响应 | 不运行产品单测，不代替业务入口 |
| cr3-qa-ledger-draft-r3-window.swift | 系统弹窗实际操作 | 每次点击前校验窗口号、标题、前台进程、坐标命中进程和窗口所有权；实际三次确认/取消分支均捕获对应回调 | 首次屏幕坐标检查失败时没有发送鼠标事件，移动窗口、重截屏后重试成功 |
| 记账新增/待办范围实现 | F-01-AC-10、todo F-07-AC-04/10/14、expiry F-07-AC-13/14 | 真实 input、tap、系统弹窗、失败和成功存储回调；同一页实例复读 | 生产源码没有改动；未运行 Node 全量/全量变异或重复项目门禁，引用既有 CR3 门禁报告 |
| 隔离与可恢复性 | 独立存储基线、保护既有本机数据 | 随机键空间静态核验、6 项运行时快照与恢复新读 | 无法证明微信 IDE 跨同 AppID 项目使用不同物理后端；仅证明本次实用键都在副本隔离前缀 |

没有修改业务预期。hook 安装时 wx 函数直接相等性观测为 false，因此该观测没有被作为 PASS 依据；实际调用序列另行记录了真实弹窗回调、指定待办键的受控失败、下一次真实删除成功及用户可见 toast。一次窗口坐标在 hit-owner 校验前置步骤未通过，没有鼠标事件发送；调整窗口位置、读取当前图像后再次确认。release 第一次读超时保留在日志内；后续同窗 currentPage 和 release 新读确认恢复干净。均归测试通道/观测方法，未记为产品 BUG。

## 缺陷台账与结论

本段新增产品 BUG：**0**。旧问题归属为缺少该路径的运行覆盖，不构成已复现产品失败。QA 未修改业务实现、正式测试断言或需求预期。方法有效性等待原 testing 维度独立复核，当前执行席不自称已由审 C 认可。

- 结果数：PASS 6；FAIL 0；BLOCKED 0；NOT-RUN 0；N/A 1（仅 OF-02 容量风险对此小用例不适用，不计 PASS）。
- 本次必需原生草稿缺口：完成，结果 PASS；AD016 整体关闭及原件有效性由主理人/独立复核席裁定。
- 未验证边界：R3 当前 fixture 不含 weight/expiry 草稿与已有非空 AI key；真实设备、跨 IDE 同 AppID 存储后端、硬件配额；其他 AD016 分支及全量工程回归。本段不将这些记为 PASS。
- 现场移交：通过主理人消息正式交还窗口 8501 / s2 操作权；仅继续可读工作在离线报告与证据清单。隔离项目保留供 AD017 续用，不关闭 IDE。

## 原始证据定位、执行时间及冻结

- 运行时活动原日志 cr3-qa-ledger-draft-r3-runtime.jsonl 共 54 行；停止业务动作后冻结副本为 cr3-qa-ledger-draft-r3-runtime-frozen.jsonl，共 54 行、完整 SHA-256 bacda08ae1a73ebdcc0e701e8c8df9ef75be79ee56a59becc0534a5b19d54c97。frozen 副本保持不可续写，后续执行新建下一段日志。
- 桌面动作时间和窗口身份记录 cr3-qa-ledger-draft-r3-desktop.log；8 张 R3 功能关键截图（cancel-modal、cancel-return、fail-modal、fail-result、fail-return、success-modal、success-result、success-return）均由 QA 实际读取并核对状态。另有 1 张旧窗口观察截图，属启动阶段记录，单独列出，不计入本轮功能截图。原始 UI 和运行业务状态同时由截图、页面栈、同对象新读以及隔离存储快照支持。
- 复现：运行 runner 的 snapshot，seed，再从当前 overview 真实点击 .q-ledger，在 .value-input 实输 123.45；真实点击 .quick-note-go，选待办分组，实际点击清空待办，再在系统弹窗实际取消/确认。失败分支在第二个弹窗前只注入一次目标 todo 键 remove fail；再次真实进设置触发成功分支。
- 现场采样时间 2026-11-19 10:18 至 10:33 +0800。项目内容与六键原始值留于受限隔离目录；普通记录不含原始密钥值。无待处理 CLI 任务。本报告冻结后本席不再写日志或操作 GUI。
- 日志解析复核：冻结 JSONL 共 54 行，54/54 均可解析为 JSON。第 1 行是本地 snapshot 记录，按记录类型不含 rc；第 2–54 行为 53 次 CLI 调用，其中 52 次 rc=0，第 52 行 release 读取超时（rc=1）原样保留；随后第 53 行页状态读取和第 54 行 release 复读均为 rc=0。记录结构已完整核过，但没有把中间失败调用记为成功。
- 可重算摘要清单：[R3 原始证据 SHA-256](cr3-qa-ledger-draft-r3-artifact-sha256.txt)，覆盖 16 份日志、脚本、审计/隔离材料及截图。在本目录运行 shasum -a 256 -c cr3-qa-ledger-draft-r3-artifact-sha256.txt，16/16 项通过。清单自身 SHA-256：15a3d0de4c935d3891f20765c883c76a681b7c2514e4514fc38cdc7cd65b9cd8。冻结运行日志 SHA-256：bacda08ae1a73ebdcc0e701e8c8df9ef75be79ee56a59becc0534a5b19d54c97。

> 历史检查点及旧窗未观察限制保留在 cr3-qa-ledger-draft-r3.md；本文件是该次新窗补验的最终执行结果。
