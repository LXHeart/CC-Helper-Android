# DEV-review-20261117-01 · AD016 TC-review-006 R4 检查点记录

日期/执行人：2026-11-19，Asia/Shanghai，QA「测得全」；阶段：CR3-FIX 定向补验检查点；run-id：AD016-R4-CP1。

代码/输入基线：隔离项目 /private/tmp/cc-helper-ad016-r3-10_kehja，微信开发者工具官方 wechatide CLI skill-call v0.3.11，基础库 3.18.0，AppID 与 R3 隔离报告所述相符。接续 cr3-recheck-baseline.json（530 项；aggregate SHA-256 3c1390ec034bcdbdbe73c7b2529c290ca7685d47569c42827caeaeea6fb46aca）及 R3 隔离报告（曾核 198 个业务文件、4 个隔离键/路径差异）。本检查点没有重算 R4 项目快照或独立运行包哈希，故 R4 实际源码/包基线与 CR3 一致性标为未复核；本次没有修改业务源码。

需求依据：T-review-001.md §3 A2、worklist-round-1.md AD016 增量裁定；范围继续仅限 TC-review-006 缺少的并存草稿、todo 栈外草稿、识别回填/迟到回调和撤销正控。fix_attempt_id=CR3-FIX。R3 的 123.45 记账三分支和其他已签范围沿用其原有实际边界，本记录不重跑、不扩大。

## AC / TC 回链与结果

| AC-ID / AD | TC-ID | 要求的方法/环境 | 实际方法/环境及步骤、预期/实际 | 证据 | 状态 / 限制 |
|---|---|---|---|---|---|
| AD016；ledger F-01-AC-10、expiry F-05-AC-11/12 与 F-07-AC-13/14、todo F-07-AC-04/10/14 | TC016-R4-01 并存草稿准备断言 | 同一模拟器会话、真实控件输入；核页面栈、同一页面对象、六键夹具 | 真实 overview 入口打开保质期表单并输入“QA R4 保质期草稿”；在布景用途经 automation_navigate 叠入体重页（真实数字键 67.5 kg）和记账页（真实输入 123.45）；真实点击记账页设置入口并选择待办分组。13:06:45 新读确认 expiry pageId 32、weight 33、ledger 34 同时留栈，值与各自之前逐页保存的对象快照全等；六键存在位 [true,true,false,true,false,false]，且与本次 seeded fixture 六项全等。直接导航仅用于组装跨模块栈，不作为待测设置入口通过证据。 | runtime-frozen.jsonl 的 R4-expiry-remember、R4-weight-remember、R4-ledger-remember、R4-combo-three-native-forms、R4-cancel-awaited；R4-expiry-before-combo.png、R4-weight-before-combo.png | PASS（仅准备与动作前断言）；清理后保留断言未执行，不能由本项推导清理成功。 |
| AD016；todo F-07-AC-04/10/14 | TC016-R4-02 todo 清理取消 | 真实 settings/todo 组入口、真实系统确认/取消和取消后同实例/数据新读 | 14:05:15 原生确认回调新读为 `confirm=false,cancel=true`；removeStorage 仍为 0，六键与 seeded fixture 全等，三个表单原实例仍在栈中且对象快照全等。截图实际读取确认取消后的界面状态。 | runtime-r4-20261119.jsonl 的 R4-cancel-after-native；R4-after-cancel-screenshot.png | PASS；取消没有写入副作用。 |
| 同上 | TC016-R4-03 todo 清理确认后失败 | 同一模拟器真实确认按钮；一次性仅针对隔离 todo 键注入删除失败；核失败提示/零数据变化/原草稿保留 | 14:08:56 原生确认回调为确认；隔离 todo 键一次性删除失败，界面出现“清空待办失败，请重试”，todo 行及六键 fixture 保持不变，三张原表单实例全等，hook 自动复位，pending=false。 | runtime-r4-20261119.jsonl 的 R4-failure-arm、R4-failure-after-confirm；R4-failure-screenshot.png | PASS；失败分支实际触达且数据未改变。 |
| 同上 | TC016-R4-04 todo 清理成功 | 同一模拟器真实确认按钮；恢复真实存储删除后核 todo 键移除、其他键/三个表单保留 | 14:13:27 原生确认回调为确认；平台删除成功，只移除 todo 键。界面显示 0 条待办并提示“已清空待办”；其他五键逐值等于 fixture，三张原表单对象仍 exact，pendingTodoFill=false。 | runtime-r4-20261119.jsonl 的 R4-success-before-confirm、R4-success-after-confirm；R4-success-screenshot.png | PASS（隔离模拟器、本次合成待办）。 |
| 同上；todo F-07-AC-04/10/14 | TC016-R4-05a todo 栈外草稿保存/正控 | 从 todo 列表真实新增入口输入，真实返回触发离页，列表真实重开；核页面栈外存储草稿与新实例回显 | 从真实 .td-add-btn 开 pages/todo/add，真实输入“QA R4 栈外待办草稿”，点击取消离页；新实例 pageId 31 显示 hasDraft=true，草稿标题原样回显，新读一致。 | 冻结日志 R4-draft-real-input、R4-draft-off-stack、R4-draft-reopen、R4-draft-positive-read、R4-draft-positive-input | PASS（栈外保存/正控子项）；仅证明草稿可恢复，清理后失效由 TC016-R4-05b 覆盖。 |
| 同上；todo F-07-AC-10/14 | TC016-R4-05b todo 清理后的栈外草稿失效 / 新建空态 | TC016-R4-04 成功后，同一运行上下文核 todoStore 草稿新读及后续入口不复活 | 清理成功后从总览真实“查看待办”入口进入 pageId 36，列表空；真实点击 `.td-add-btn` 进入 pageId 37，新实例标题为空、hasDraft=false。随后重开新增入口 pageId 39 再次读到空表，并真实点击 `.td-cancel` 返回待办列表；列表新读 undo=null。 | runtime-r4-20261119.jsonl 的 R4-real-todo-entry、R4-todo-list-before-add、R4-real-add-entry、R4-real-add-state、R4-reopen-add-state、R4-real-cancel-add；R4-real-add-screenshot.png | PASS；清理后的新增表单未复活先前的栈外草稿。 |
| todo F-07-AC-10/14 | TC016-R4-05c 清理后触发旧撤销 | 清理成功后在同一会话实际触发旧撤销引用，并新读 todo 存储/列表 | 清理后的待办列表读数为 undo=null、todoRows=[]，无可见撤销条；未能从该界面触发原撤销动作，也未执行旧撤销回调的直接真实入口。 | runtime-r4-20261119.jsonl 的 R4-todo-list-before-add（清理后 undo=null / rows=[]） | NOT-RUN；清理后未实际触发原撤销，不能据“无撤销条”宣称旧撤销动作回归通过。解除需 testing 核实同一清理后会话存在可从真实入口触发的旧撤销路径，并在动作后新读同一待办对象；否则维持未验证。 |
| 同上；F-07 迟到识别失效 | TC016-R4-06a 受控迟到回调 | R4 Node controlled network boundary；只支持该桩边界断言 | 现存 ad016-tc006-r4-node.log 显示 17/17；其中 DQ late network extraction fail/success 两项通过，失败保留有效回调、成功拒绝 stale callback。日志未绑定 R4 当前模拟器构建/包摘要，故单列受控 Node 佐证。 | ../ad016-tc006-r4-node.log，SHA-256 fa40bc324864c002f3159408618aeceb7d68a560007bc48a269da28a672992dd | PASS（仅既有受控 Node 边界）；不证明模拟器/真实 MiniMax 服务运行，也不代替本次原生识别回填清理后检查。 |
| 同上；F-07 迟到识别失效 | TC016-R4-06b 真实识别及清理后的迟到回填 | 真实密钥、真实服务请求、模拟器清理/回调后同表单读 | R4 快照及页面新读均表明隔离项目 AI key 不存在；本次没有可授权真实服务请求，没有发出识别请求。 | r4-preflight-20261119.runtime.json、runtime-frozen.jsonl 的 R4-modal-blocked-state（aiKeyPresent=false） | BLOCKED（真实服务必要前置缺失）；不是产品失败。解除需隔离测试环境具备授权的真实 AI key/服务条件，并且桌面可交互；禁止把密钥值写入记录。 |
| 同上；todo F-03-AC-02/10/12 | TC016-R4-07 撤销正控 | todo 列表真实勾选完成→确认写入后真实撤销→同 ID 真实新读 | 合成待办 qa-ad016-todo 经真实勾选后，新读 done=true 且撤销条可见；真实点击撤销按钮后，同一模拟器 pageId 28 新读同一 ID done=false。运行时没暴露 undoState 内的任务 ID（记录为 null），但前后同一合成存储 ID 与 done 状态对照成立。 | 冻结日志 R4-undo-complete、R4-undo-committed、R4-undo-real-tap、R4-undo-new-read、R4-undo-restored-row-locate；R4-undo-restored.png | PASS；限模拟器该对象。 |
| 六键保护与恢复（D-221 / 本测试快照） | TC016-R4-08 原值恢复与干净释放 | 私有 0600 快照恢复六键，排空/关闭在途交互，再冷刷新核原值、无 probe/待办草稿/弹窗 | 确认无未决 modal、无在途写、armed=false 后，14:51:43 使用 0600 快照恢复，六键 exact 均为 true、存在位 `[true,true,false,false,false,false]`。模拟器冷刷新后新 runtime 的六键再次逐项 exact；stack 仅 overview，writable=true、loadError=false、pending=false、maintenance=false、r3Probe=false、r4Probe=false、pendingTodoFill=false。干净状态新读确认 todoRows 空、无 modal/removal/notice/hook，AI key 缺失。 | runtime-r4-20261119.jsonl 的 R4-pre-restore-state、R4-restore-0600、R4-restore-value-digests、R4-cold-refresh、R4-release-check、R4-clean-runtime-state、R4-post-refresh-value-digests；0600 私有快照（不披露原值）；R4-clean-overview-screenshot.png | PASS；冷刷新释放探针与 wx hooks，原六键 exact 恢复。 |

## 现场与副作用（交接时必须保留）

检查点续跑后，真实取消、受控失败、平台成功均已触发并有新读。恢复前已返回 overview pageId 27，确认无在途写、无未决原生弹窗、一次性失败 hook 复位；此前三张表单的对象快照全等，但导航返回后已不在页面栈。清理成功后真实 todo 列表为空，新建页标题为空且 hasDraft=false。

后续恢复顺序已按记录实际完成：真实取消→独立确认的受控失败→独立确认的平台成功→新建入口草稿失效读→恢复原快照→模拟器刷新→新 runtime 六键核验。冷刷新首次通过 runner 错传 `refresh` 工具别名，CLI 明确返回 `INPUT_ERROR / unknown tool: refresh`（runtime 第104行 rc=1）；调用在工具名解析阶段拒绝，未触发模拟器操作、无状态副作用。14:55:48 按 skill 正确调用 `simulator_refresh` 一次成功（第105行 rc=0），之后新 runtime pageId 42 和 clean flags 均通过；这次重试安全，因为第一次未执行任何刷新或业务操作。未关闭 IDE，保留在干净 overview。

当时的恢复计划（已由下方 14:05–14:57 完成段取代）：先由有可操作桌面的人接续该隔离窗口，核弹窗仍在后实际点击“取消”，确认回调、0 次删除、六键 fixture 和三个原页面实例均保持；再新开确认弹窗做一次失败和一次成功分支，逐支核回调与新读；成功分支后补同一上下文的三个草稿/识别临时态失效断言。最后待无确认弹窗、无在途写后以 0600 初始快照恢复六键，刷新到干净 runtime，核六键逐项 exact、AI key 仍缺失、无维护/重载、r4Probe=false、todo 栈外草稿无残留，再释放模拟器操作权。不要直接重放仍未决弹窗动作或不经状态检查刷新。

## 改动覆盖

| 改动文件/行为 | TC/方法及依据 | 当前版本结果/证据 | 缺口 |
|---|---|---|---|
| R4 QA runner ad016-r4/run.py（本次新建测试辅助脚本；不改产品源） | TC016-R4-01/02/05/07/08，针对官方 CLI 返回逐次追加响应 | runtime.jsonl 110 行、110/110 可解析；新增段 47 行独立冻结。业务通过/输入错误均保留原始 CLI envelope、stderr 或错误回溯。首次刷新 alias rc=1 是工具输入错误，无模拟器副作用；规范调用 `simulator_refresh` rc=0。 | 该 runner 是隔离模拟器 QA 辅助工具，不是项目常规回归脚本；本次未改业务源码或正式断言。 |
| 隔离模拟器已有业务页 | TC016-R4-01/02/05/07 | 三张草稿并存、todo 栈外草稿正控、撤销同 ID 新读与真实确认框出现均有 CLI 原始响应及截图。 | 按 R3 既有 198 文件隔离记录接续；本检查点未重新构建或复核 R4 实际运行包与完整源码哈希。 |
| ad016-tc006-r4-node.log | TC016-R4-06a；DQ late network controlled tests | 既有输出 17/17，两个迟到网络回调子项 PASS；作为受控 Node 证据引用。 | 不证明模拟器运行、真实服务请求或已捕获实际迟到响应；受影响范围不据此扩充为原生 PASS。 |

无新增产品 BUG；本段只出现环境阻塞和覆盖未完成，不能据此判定实现缺陷。

## 更新后的当前结论、证据与恢复指针

- TC 结论：PASS 8（并存草稿准备、清理取消、清理失败、清理成功、栈外草稿正控、清理后新建页不复活、撤销正控、六键恢复与 runtime 清理）；FAIL 0；BLOCKED 1（TC016-R4-06b 真实服务迟到识别）；NOT-RUN 1（TC016-R4-05c 清理后实际触发旧撤销）；N/A 0。TC016-R4-06a 的受控 Node 两例 PASS 单列，仅覆盖受控网络回调边界，不能替代 R4 原生运行或真实服务。
- fix_attempt_id=CR3-FIX。R4 没有修改业务源码或正式断言；隔离项目 198 个业务文件/4 个隔离键差异沿用已记录的离线基线核对，本次仍未重建或签发运行包摘要。
- 恢复后六键以独立摘要逐项核对：main SHA-256 `bab9d11495934e49f81425bc3e5f1e02d7722e1cc3ff55797e6a2072c125fae6`（present）；prefs `0feaca5e066eb015b1e851eef670c432c7aef4351862689c3d08a191c0eaf880`（present）；aiKey、todo、corrupted、undo 均 absent，absence marker SHA-256 `398b676e47d03a29016ee92fe378b8b4f1b3e965390c4c64ce78d27f79df74d1`。恢复前后六项 exact；不记录原值。快照保持 mode 0600。
- 保留原 `runtime-frozen.jsonl`（61 行）及 `runtime-resume-20261119.jsonl`（2 行），均为活动日志对应前缀；`runtime-activity-20261119-1350.jsonl` 是两段拼接并冻结的历史 63 行检查点；新增 `runtime-r4-20261119.jsonl` 冻结活动行 64–110（47 行）；当前活动 `runtime.jsonl` 共 110 行，110/110 JSON 可解析。SHA-256 分别为：冻结首段 `0cc8e2b3d4e13997f8b8d339e38cd65c1700823bc4d5b568183ff1bddf768349`；只读续段 `5374aba3c7a5d7b727af26c0db9800b9d479f07bc0cb1af08c5ac38bbd70ef56`；历史 63 行检查点 `6d7ae8d2ed45746e1f689579db06148e6c3a1d8f8677ae7cc61668b8fcd9b443`；R4 新增段 `99c778b958758e716cda3ebba659cb5f62091b8f5149a23276226360c2f81bff`；当前全活动日志 `f5f419736b0c752fc9cf28bc8aaedb1e697c7a5b3d7718695dd290d42e776fa8`。最终哈希清单 `evidence-sha256-r4-20261119.txt` SHA-256 `9ce9c254c231c68af347821c88cca659642d5a82a1d58bdce1470720054eb79e`。
- 真实模拟器清理三个分支、栈外草稿不复活及原值恢复/探针释放已完成；清理后旧撤销动作未触发，另列 NOT-RUN。未获得授权 AI key，因此真实 MiniMax 识别/迟到回填仍 BLOCKED，不能以 Node 17/17 代替。AD016 尚不能整体关闭，因真实服务链路缺少授权前置且清理后旧撤销动作未实测；无新产品 BUG。
- GUI/CLI 交接：完成后停留在隔离项目干净 overview pageId 42；无弹窗、在途操作、待处理写、hook 或 probe。QA 已结束此段独占操作权；不关闭开发者工具，供主理人安排后续核验/服务保留。原 testing 审查员独立复核尚未取得。

## 恢复续跑补记（2026-11-19，13:37–13:50 +0800；历史检查点，后续完成记录已更新结论）

run-id：AD016-R4-CP1-resume；fix_attempt_id：CR3-FIX。续跑仅做只读状态、截图、桌面通道可用性及隔离源文件哈希核对，没有向模拟器发起写操作。

- 13:37:46.189，复用原 QA runner 的只读 automation_evaluate 新读：页面栈仍含 expiry pageId 32、weight 33、ledger 34 和 settings 35；三个表单实例与记录的对象快照 exact；六个测试键仍与本次 seeded fixture 全等，存在位为 [true,true,false,true,false,false]；待办行 qa-ad016-todo 仍在。真实 wx.showModal 的结果仍为 null，removeStorage 调用为 0，失败 hook 未 armed，pending=false、maintenance=false、r4Probe=true。这不是原始六键恢复状态。
- 13:38:48.370，通过官方 simulator_screenshot 获取截图并实际读取：真实“确认清空待办”对话框仍覆盖设置页；未点击取消或确定。复核后不曾刷新、导航、重开 IDE 或写隔离存储。
- 官方 automation_runtime_info --action currentPage 后续只读显示仍在 settings pageId 35。automation_element_action --help 确认元素操作要求页面 selector；本轮检索工具索引/注册文档未发现能直接操作小程序原生系统 showModal 的 CLI 动作。调用 hook/callback 或模拟 API 会绕过要验证的原生确认，不能替代真实交互。
- 桌面可操作性：本轮 CUA 应用枚举显示微信开发者工具进程运行，但 getApp 以显示名称绑定失败，之后以 bundle id 和 /Applications/wechatwebdevtools.app 路径绑定均返回 cgWindowNotFound。没有成功取得该窗口的 AX 树或桌面截图，也没有发送任何桌面输入。旧窗口辅助脚本在冻结日志中两次以 cannot match target AX title 失败，本轮未重放。最近一次可核的前台状态仍是先前记录的 loginwindow（13:14:57.750）；因此当前是否已解锁未知，不能称桌面已恢复。
- 活动 runtime.jsonl 现有 63 行、63/63 可解析；原 runtime-frozen.jsonl 保持 61 行且仍为其前缀、未改写。新建 runtime-resume-20261119.jsonl 单独冻结本次追加的两条只读记录（62–63），2/2 可解析；活动日志与两份冻结段不可混称同一文件或同一哈希。
- 离线源码基线复核记录于 r4-resume-source-check.json：CR3 的 530 项源基线在工作区零漂移；隔离项目 198 个业务文件与 R3 预期一致，只有标记为隔离用途的 4 个键/路径变更，没有新增隔离差异。它只核磁盘源文件，未重编译，也未签发运行包哈希或证明已加载 bundle 与磁盘一致。
- 可重算增量摘要：旧冻结运行日志 SHA-256 0cc8e2b3d4e13997f8b8d339e38cd65c1700823bc4d5b568183ff1bddf768349；本次两行冻结段 SHA-256 5374aba3c7a5d7b727af26c0db9800b9d479f07bc0cb1af08c5ac38bbd70ef56；当时活动日志 63 行状态的 SHA-256 为 6d7ae8d2ed45746e1f689579db06148e6c3a1d8f8677ae7cc61668b8fcd9b443，现以历史快照 `runtime-activity-20261119-1350.jsonl` 保留。该旧续跑清单中的活动日志摘要对应此历史 63 行状态；路径 `runtime.jsonl` 后续已追加至 110 行，故该旧摘要不匹配当前文件。当前活动日志 SHA-256 为 `f5f419736b0c752fc9cf28bc8aaedb1e697c7a5b3d7718695dd290d42e776fa8`。本次原生确认框截图 R4-resume-modal-observe.png SHA-256 0c6dc7c38879c98abc816746ab811377a6af0eb783149287edfd0ee378e4f7ee；离线源核对 JSON SHA-256 fb553e8cb66070098ab3315e055d4828af4f01378fe56e9973b79621cb68aae2。历史 63 行检查点和续跑增量材料的索引见 evidence-sha256-resume-20261119.txt。
- 解阻条件与下一步：必须有已解锁且可观察/绑定的桌面会话，能操作已存在的窗口 8501；恢复后先重读窗口/弹窗/存储，确认仍为本条记录的现场，再从当前对话框实际取消并断言回调与 0 次删除。取消通过后，才依次新开确认框执行受控失败和真实成功；然后检查待办栈外草稿失效，最后才可在无待决弹窗/在途写时按 0600 快照恢复六键并新读验证 r4Probe=false。用户尚未提供真实 AI 测试凭据；真实服务识别仍 BLOCKED。不得以 Node 受控结果替代真实服务或原生清理验证。
- 当前状态/交接：表内结果不因这次只读续跑改变，AD016 仍为“采纳-阻塞 / 证据受阻”；未新增 BUG。QA 仍持有 window 8501、微信 CLI 与该 GUI 的独占操作权，但当前没有有效桌面绑定，现场不能安全操作。用户解锁并使既有窗口可被可视化工具访问前，本席只保留现场，不恢复 fixture、不卸载 probe、不刷新或开启第二窗口。完整方法、范围及结果待原 testing 审查员独立复核；当前没有该复核结论。

## 原始证据索引

- 本轮活动日志：runtime.jsonl（110 行）；历史 63 行检查点 runtime-activity-20261119-1350.jsonl；原冻结段 runtime-frozen.jsonl（61 行）；续跑冻结段 runtime-resume-20261119.jsonl（2 行）；本轮原生动作/恢复段 runtime-r4-20261119.jsonl（47 行）；最终哈希索引 evidence-sha256-r4-20261119.txt。
- 原始截图：R4-cancel-modal.png、R4-resume-modal-observe.png、R4-after-cancel-screenshot.png、R4-failure-screenshot.png、R4-success-screenshot.png、R4-real-add-screenshot.png、R4-clean-overview-screenshot.png、R4-expiry-before-combo.png、R4-weight-before-combo.png、R4-undo-restored.png。
- 客户端状态和运行时前置：r4-preflight-20261119.json、r4-preflight-20261119.runtime.json。skill-call v0.3.11，versionRelation=equal、loginExpired=false、cliTokenRequired=false；隔离项目启动页 overview pageId 23。
- 隔离快照：/private/tmp/cc-helper-ad016-r3-10_kehja/qa-ad016-r4-snapshot.private.json，权限 0600；记录不披露原始存储值。
- 原测试依据：../cr3-recheck-baseline.json、../T-review-001.md、../../reviews/DEV-review-20261117-01/worklist-round-1.md。
- 最终页面：隔离项目干净 overview pageId 42；恢复后的六键逐项 exact；r4Probe=false、无待决 modal/写操作/失败 hook；开发者工具保持打开。GUI/CLI 操作权已向主理人交还。

