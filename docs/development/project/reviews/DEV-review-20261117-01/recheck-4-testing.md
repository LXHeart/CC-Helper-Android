# DEV-review-20261117-01 · AD016 R4 testing 技术复核

日期：2026-11-19（Asia/Shanghai）。复核对象为 AD016 / TC-review-006 的 R4 增量，按 T-review-001.md §3 A2、worklist-round-1.md 的 AD016 关闭条件核验；这是已知问题的定向复核，不是盲审。项目 HEAD：9000bd6402f5e5ab037e79ccf58f4644b5e257bd。R4 证据声明的运行环境是隔离项目 /private/tmp/cc-helper-ad016-r3-10_kehja、wechatide CLI skill-call 0.3.11、基础库 3.18.0。QA 的离线核对记录称 530 项工作区基线与 CR3 相同、198 项隔离项目仅有预期 4 个隔离差异；该 JSON 有清单哈希支持，但记录明确只核磁盘文件，没有签发运行包指纹或编译回执。因此本复核接受日志中可观察到的模拟器会话，不认证实际加载 bundle 的字节身份。

本席只读检查测试记录、测试辅助脚本、JSONL、清单、相关截图与既有 testing 复核；未操作 GUI、微信 CLI/MCP、模拟器或存储，未运行 QA 脚本/测试，也未检查或修改生产源码。除本报告外没有执行写入。

## TC-review-006 断言复核

| AC / TC | 要求方法与断言 | R4 实际方法、证据及判定 | 限制 / 影响 |
|---|---|---|---|
| ledger F-01-AC-10；expiry F-05-AC-11/12；todo F-07-AC-04/10/14；TC016-R4-01 | 同一模拟器栈中有未保存的 ledger 123.45、weight 67.5 kg、expiry 草稿；用真实模板输入/入口，核页面对象与测试键基线。 | runtime.jsonl 行 36、44、49–57（冻结段对应行）显示真实页面输入后 expiry pageId 32、weight 33、ledger 34 同时在栈，form/金额值与各自记录快照相等；设置入口和 todo 分组是实际元素 tap。行 50 显示六个测试键均与 fixture 相等。R4-expiry-before-combo.png、R4-weight-before-combo.png 已读取。PASS（仅组合准备及动作前断言）。 | 组栈中间使用 automation_navigate 仅作布景，不把它当待测入口通过证据。该项不证明清理结果或页面返回。 |
| 同上；todo F-07-AC-04/10/14；TC016-R4-02/03/04 | 真实待办组入口和系统确认弹窗；取消、受控删除失败、真实删除成功各自新读状态并返回原表单实例。 | 行 64 记录 cancel 回调 confirm=false/cancel=true、零 removal、六键与 fixture 相等、三个原表单引用仍 exact；行 68 记录 confirm 回调、一次性 todo-key controlled-fail、失败提示、待办仍在且六键不变；行 71 记录第二次 confirm、平台删除成功、todo 行/键消失而其余五键仍与 fixture 相等，三个原表单引用仍 exact。行 65/69/72 截图分别支持取消后仍有 1 条、失败后仍有 1 条、成功后为 0 条；运行时 notices 有失败/成功文案。分支动作及对应存储断言 PASS（隔离模拟器/合成待办）。 | 这三次结果读取时当前页仍是 settings pageId 35；表单只证实仍在栈且对象快照 exact。行 75 随后直接 navigateBack --delta 4 到 overview pageId 27，没有把原表单返回到栈顶并新读其可见状态。故“并存对象未被清理改写”有证据，但本组合场景的“返回同一表单实例”子断言为 NOT-RUN，不能把 QA 对 TC02–04 的整条 PASS 原样采信。R3 已通过的 ledger 单表单返回结论仍只限 R3 场景。 |
| todo F-07-AC-04/10/14；TC016-R4-05a | 从真实新增入口输入栈外草稿、离页后重开，正控应恢复原标题。 | 冻结行 21–29：.td-add-btn/标题输入/取消均经真实元素动作；离页后再开 pageId 31，hasDraft=true、标题为“QA R4 栈外待办草稿”。PASS（栈外保存/回显正控）。 | 仅证明清理前可恢复，不能单独证明清理会使其失效。 |
| todo F-07-AC-10/14；TC016-R4-05b | 上述草稿存在时成功清理，真实总览待办入口重开列表及新增页，核旧草稿不再出现、状态为空。 | 草稿正控先于清理；成功清理在行 71。行 81/85 是总览“查看待办”和新增按钮的实际 tap；行 84 列表空，行 87 pageId 37 新实例 title=""/hasDraft=false；行 91/95 重开后行 94 列表仍空、行 96 pageId 39 仍为空态。PASS（栈外草稿清理后不复活；模拟器）。 | 清理后的新增页截图 R4-real-add-screenshot.png 已读，显示标题为空。无真实识别临时结果参加此用例。 |
| todo F-07-AC-10/14；TC016-R4-05c | 成功清理后实际触发旧撤销引用，并新读同一待办对象，证明旧撤销不能复活任务。 | 行 84/94 只读到 undo=null、todoRows=[]；清理后没有可点击撤销条，也没有执行旧撤销回调。NOT-RUN。 | 无撤销控件只能说明当前 UI 没有可见撤销入口，不证明旧回调失效。解除需在清理后同一会话找到真实可触发的旧引用，执行后新读同一 ID；若无可触发路径，记录该必要验证仍未完成并由主理人处理，不可据当前无撤销条判 PASS。 |
| F-07 迟到识别失效；TC016-R4-06a | 受控网络边界测试只证明其 stub/Node 断言，不代替模拟器或真实服务。 | ad016-tc006-r4-node.log 为 17/17，测试 13/14 两例核清理失败保留有效回调、成功拒绝 stale callback。该日志是 Node controlled test；测试正文用替身接收请求并送入合成响应。PASS（仅受控 Node 边界）。 | 不是真实 MiniMax 请求、不是 R4 模拟器原生识别，也不绑定运行包。不得称为真实服务或原生通过。 |
| F-07 真实识别与清理后的迟到回填；TC016-R4-06b | 有授权的真实 AI key/服务请求，在清理/回调后读原表单，核真实回填是否被拒。 | R4 预检和行 61 显示 aiKeyPresent=false；本次没有发出识别请求。BLOCKED（必要授权/服务前提缺失）。 | 不构成产品失败。解除需合法授权测试 key 与可用服务，在隔离环境实际运行并记录请求、回调和同表单新读；不记录密钥值。Node 两例不能解除此阻塞。 |
| todo F-03-AC-02/10/12；TC016-R4-07 | 真实勾选完成后真实点撤销，以同一 ID 新读 done=false 作为正控。 | 行 9–15：合成 qa-ad016-todo 从 done=false 经模板 checkbox 到 done=true 且撤销条可见；真实撤销按钮 tap 后，同 ID 新读回 done=false。对象 ID 在 undoState 内不可见，但前后行对象 ID 与 done 状态可对照。PASS（正常撤销正控，模拟器）。 | 该正控不验证清理后旧撤销引用；与 TC016-R4-05c 分开。 |
| 六键保护/恢复；TC016-R4-08 | 无在途操作/未决确认时恢复私有快照，逐键比对；刷新后核原值、空态及探针清理。 | 行 101–103 记录恢复前安全状态、0600 快照恢复及六键 exact/digest；行 104 的 refresh 返回 INPUT_ERROR、source=input、reason=unknown_tool、unknown tool: refresh；行 105 紧接唯一一次 simulator_refresh 返回成功，行 106 新 pageId 42；行 107/108/110 再核六键 exact、可写、无 loadError/pending/maintenance、r3/r4 probe false、待办为空、无 modal/removal/notice/hook，刷新前后摘要一致。PASS（模拟器刷新/释放和快照精确恢复）。 | rc=1 是调用名解析阶段拒绝，没有触发刷新/业务动作；行 104 后没有状态写入，故行 105 的重试有日志证据支持安全性。此结论限本次未知工具名输入错误与随后的成功调用，不泛化为任意 rc=1 都可重试。没有开新 IDE 进程/真机冷启证据。 |

## 证据与历史结论核对

evidence-sha256-r4-20261119.txt 本身 SHA-256 为 9ce9c254c231c68af347821c88cca659642d5a82a1d58bdce1470720054eb79e，清单所列 11 个日志/截图/runner 文件均存在且摘要匹配。JSONL 均可解析：runtime-frozen.jsonl 61 行（0cc8e2…）、runtime-resume-20261119.jsonl 2 行（5374ab…）、历史合成检查点 63 行（6d7ae8…）、R4 增量 47 行（99c778…）、当前 runtime.jsonl 110 行（f5f419…）。历史 63 行确为前两段逐行拼接；R4 冻结段逐行等于当前活动日志第 64–110 行，当前日志前 110 行也等于冻结首段、只读续段和 R4 段的顺序拼接。Node 日志 SHA-256 fa40bc… 与报告一致，17 个 case 的日志没有跳过。截图已读取：并存的 expiry/weight 输入、取消/失败/成功后的待办数、清理后空白新增页及清理现场均与记录相符。

历史 evidence-sha256-resume-20261119.txt 把 63 行时期的摘要 6d7ae8… 写在 runtime.jsonl 路径下；与当前 110 行活动文件比对会不匹配，但它与保留的 runtime-activity-20261119-1350.jsonl 完全匹配，QA R4 记录已解释这一历史别名并给出当前日志的新摘要。该历史清单其余列项均匹配，r4-resume-source-check.json 摘要为 fb553e…。因此将旧清单作为历史检查点读取，以 R4 清单作为当前权威；没有发现当前 R4 清单或其引用的原件哈希矛盾。

recheck-3-testing.md（2026-11-19 的 R3 增量）曾仅对未保存 ledger/add 的 123.45 草稿经待办清理三分支并返回同一实例判 testing 方法 PASS；它同时明确完整 TC-review-006 / AD016 仍 BLOCKED，因 R3 未测同栈 weight/expiry、栈外草稿、清理后识别回调和撤销正控。R4 改变了其中多项的证据状态：同时栈草稿准备、todo 栈外草稿正控及清理后新实例空态、正常撤销正控、六键恢复和探针释放已有 R4 证据；R3 的旧子项 PASS 仅按其原范围沿用。R4 没有补成真实识别，也没有实际触发清理后旧撤销；另未在三分支后实际返回/显示组合原表单。因此不得把此前 BLOCKED 改写为当前完整 PASS。

## AD016 当前 testing 裁定

**AD-DEV-review-20261117-01-016 / R-DEV-review-20261117-01-testing-003：BLOCKED（testing 证据未闭环），不可判 PASS。** R4 在模拟器完成了多个有实际输入、真实元素事件和存储新读的增量，但完整 TC-review-006 仍有必需断言未判定；没有证据表明产品失败，本增量不新报产品 BUG。

集中缺口与解除条件：

1. TC016-R4-05c / todo F-07-AC-10/14：清理后未实际触发旧撤销。QA 需提供可达的真实旧引用操作，并在动作后对同一对象新读；否则继续标 NOT-RUN。
2. TC016-R4-06b / F-07 真实识别迟到回填：无授权 AI key、无真实请求，属 BLOCKED。提供隔离授权服务条件后执行真实链路并新读原表单；不得以 Node 17/17 代替。
3. TC016-R4-02/03/04 的“返回同一组合表单”子断言：R4 只在设置页观察三个旧 page object 仍在栈且数据 exact，随后直接返回 overview，没有把原 ledger/add（连同 weight/expiry 栈）恢复到栈顶并读取实际显示状态。对 TC-review-006 的组合场景补真实返回/新读，确认三个未保存值、页面 ID 与 todo/其他键结果仍符合预期。R3 单表单返回 PASS 不覆盖此并存状态。

此外，R4 没有独立运行包指纹或编译回执。本报告没有复核生产源码，故将 QA r4-resume-source-check.json 作为其磁盘基线声明引用，不把它升级成 bundle 身份证明；补包身份信息可解除该限制，但前述未执行/受阻断言已足以阻止完整 PASS。其余原 AD016 条件只能按已有效原件的既有限定范围沿用，不由本报告扩大。无 N/A；TC016-R4-05c 为 NOT-RUN，TC016-R4-06b 为 BLOCKED，其余表列均为限定范围 PASS 或相应的“组合返回”NOT-RUN 子断言。
