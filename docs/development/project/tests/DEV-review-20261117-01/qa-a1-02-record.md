# DEV-review-20261117-01 A1-02 独立定向回归

2026-11-17 Asia/Shanghai，QA「测得全」`/root/qa_review_intake`。`fix_attempt_id=DEV-review-20261117-01-A1-02`。**本段 PASS：原撤销失败重试与安全日志红例已通过；相关影响面97/97、新原生失败撤销→真实点击重试通过。A2开发所需持久化基础依赖已满足。** development 有效失败仍为此前1次，本段无新增有效失败；不清零历史计数，不由QA关闭全项目BUG/独立验收。

A2完整journal、A3、B尚未实施/验证。此前原生账目系统确认框 BLOCKED 与完整原型视觉配对 NOT-RUN 保留；本段未声称这些已解除，也不以97项代替全项目门禁。它们不阻塞A2实现依赖，终局仍须按适用条件处理。

## 基线与范围

- 授权 D-220/D-221、T-review-001/A1；预期 architecture/data-model v2.0、IF05/06、todo F-03-AC-02/03/06/11/12。沿[前段记录](qa-a1-record.md)的既定规则，未翻转旧预期。实读作者 `mini-a1-02-receipt.md` 与增量diff。
- 生产输入HEAD `9000bd6402f5e5ab037e79ccf58f4644b5e257bd`。实跑工作区21文件聚合 `67c24fbd56c53cbd782569a1604757104b31bb5d627a9f74f8125a3461137291`，与[mini-a1-02-source-baseline.json](mini-a1-02-source-baseline.json)一致；本段开始/结束 verify 均 exit0，`changed_files=[]`。证据：`qa-a1-02-source-before.log`、`qa-a1-02-source-after.log`。
- 作者增量仅 `miniprogram/pages/todo/index.js` 与 `miniprogram/utils/storage.js`。QA只新增 `miniprogram/tests/review-a1-02-retry.test.js` 及本段证据；前段17个测试/辅助文件哈希全部未变，原失败断言完整保留。测试SHA与完整命令/起止时间见[qa-a1-02-test-baseline.json](qa-a1-02-test-baseline.json)，聚合 `8b0445f4fd57833b4de4ce9fc49947648bc44e53241b0e467b48180a334f4068`。
- macOS / Node v22.22.3。Node载入真实 app、storage、todo、Page 调用链，只替身外部wx IO与可控计时调度；没有换掉生产 mutate/persist/onUndo。测试中的时钟推进执行注册的计时回调，不直接改变业务状态；另显式执行已取消的旧回调以验证对象身份保护（模拟旧回调已排入事件队列的边界），不将其称真实系统计时器行为。
- 原CLI成功接线/布局与A1其余46项原正式子范围证据按差异无影响有据采信；本次仍重跑有直接依赖的review-a1-pages/todo-pages/queue/clear-results。未重复211套件、全量mutation、全项目npm或A2/A3/B。

## 运行记录与计数

| run-id / 完整命令定位 | 实际结果 | 证据 |
|---|---|---|
| 原AC12 `node --test --test-name-pattern=F03-AC12 miniprogram/tests/review-a1-pages.test.js` | 2 PASS /0 FAIL，exit0 | qa-a1-02-ac12-original.log |
| 原安全日志 `node --test miniprogram/tests/clear-results.test.js` | 10 PASS /0 FAIL，exit0 | qa-a1-02-logs-original.log |
| 新边界 `node --test miniprogram/tests/review-a1-02-retry.test.js` | 14 PASS /0 FAIL，exit0 | qa-a1-02-boundaries-first.log |
| 最终相关影响面 `node --test miniprogram/tests/review-a1-pages.test.js miniprogram/tests/t-todo-001-pages.test.js miniprogram/tests/storage-queue.test.js miniprogram/tests/clear-results.test.js miniprogram/tests/review-a1-02-retry.test.js` | **97 PASS /0 FAIL /0 skipped /0 cancelled，exit0** | [qa-a1-02-focused.log](qa-a1-02-focused.log) |
| 新测试node --check；tests差异git diff --check | exit0 | qa-a1-02-syntax.log；qa-a1-02-diff-check.log |
| 隔离反向变异3组 | 3/3被正式断言抓红，真实源码未改 | qa-a1-02-sensitivity.json / .py / 三个同前缀log |
| 模拟器真实事件：完成→失败撤销→实点重试→返回再进 | PASS；一次注入失败确实命中，真实原始存储未写 | [qa-a1-02-native.log](qa-a1-02-native.log)及3张截图 |

上表早期小批次都包含在最终97中，不累加为额外通过数。旧A1-01的213分段用例/4红属于历史，不改写；本次同断言新版本结果消除其中4红。没有测试预期迁移或测试自修失败；新增用例首跑全部通过。

## AC / 改动覆盖回链

| AC / IF / P-ID | TC-ID与实际方法 | 原始证据 / 实际结果 | 状态及边界 |
|---|---|---|---|
| todo F03-AC12/06，IF06 | 原TC-review-004 F03-AC12 undo/uncomplete；一次写fail后原条/生成条/计数/事件/输入→原对象重试→冷读 | ac12-original与focused；两种动作重试均成功；undo确实删除其生成子条 | PASS，原反例闭环 |
| F03-AC02/03/06/12 | TC-review-004-A102-01：hold首undo写；双击只1次请求；推进7秒仍pending；失败后新窗口4999ms内retry；冷读A/B | retry.test.js及boundaries/focused；原A/子条对象正确，成功后2条未完成，仅成功undo埋点 | PASS，Node受控时钟/IO |
| F03-AC03/12 | A102-02：失败后的4999ms有条、5000ms消失；无二次写，不改原任务 | 同上 | PASS，不把永久保留撤销条当修复 |
| F03-AC11，IF06 | A102-03 × success=false/true：A undo在途→真实B完成进入队列→旧timer和结果不得清B→撤销B→冷读 | 同上；仅B子条删除，A状态服从其实际落盘结果 | PASS，共2个竞争分支 |
| F03-AC11；会话失效约束 | A102-04 × unload/invalidate × success/fail：请求在途后结束页面/会话，实际释放回调后无setData、无新timer | 同上；原操作成功时仅磁盘动作结果保留，失败时盘原值保持 | PASS，共4分支；不替代A2全会话协调 |
| F03-AC11 | A102-05：failed undo前已入队clearDone，确认回调触发→冷读目标消失→旧undo不得复活 | 同上 | PASS（Node确认桩）；不称原生系统确认已验 |
| 旧安全日志约束；IF05原始error不出日志 | TC-review-A1-LOG-A102-01 × main/prefs/corrupted/aikey：目标删fail且仍在，值与errMsg/message分别置PRIVATE哨兵 | focused：固定storageRemoveFailed+内部key，值/原error均不出现；失败返回/原值正确 | PASS，共4分支；不扩称所有项目日志安全审核完成 |
| IF05缺键可靠确认 | LOG-A102-02：remove缺键fail但成功枚举无键，幂等成功 | focused：无failure warning | PASS，避免安全日志引入假错误噪声 |
| F03-AC12/06；project P7/R-0/HZ/CT | TC-review-004-native-A102：真实WXML勾选→undo→注入失败→再查询并tap相同undo按钮→新读→重入页 | native.log；写次数0→2（1失败）→3，失败后undoVisible=true/task=A、done=1/3条；成功后undo=false/done=0/A+B两条 | PASS，IDE业务事件真实；存储故障由外部合成map提供 |
| 前段TC001/002/005/009/010、OF01/02/WT-P03 | 其余读取/副本/分类/新读逻辑无源码增量；影响到主库删除/清理与todo页面的必要套件本次已跑 | 前段qa-a1-record与本次focused | 有据引用已运行子范围。物理IO/真机故障、完整A2恢复NOT-RUN |

新增测试只一个文件，14项：9项撤销/时序/生命周期 +5项日志。反向变异分别去掉timer身份/pending保护、去掉unload/invalidate actionVersion失效、把原始存储值加入日志；全部触发testCodeFailure，而非环境错误/测试挂起。其变化在临时副本，已自动清理。**测试有效性待审C独立复核，本席不自称审C认可。**

## BUG台账与修复结算

| BUG | 原现象 / 本次证据 | 修复基线 | 当前状态 |
|---|---|---|---|
| BUG-review-004（AC12剩余项） | A1-01 undoState/data.undo在失败后消失；A1-02原断言通过，补边界/原生重试通过 | A1-02 / 67c24fbd… | 本次定向回归PASS，交主理人/审查闭环；原development失败1保留 |
| BUG-review-A1-LOG-001 | A1-01 3安全键名日志红；A1-02原3红通过，并安全哨兵/缺键正控通过 | 同上 | 本次回归PASS，安全与测试席独立复核未替代 |
| 原生账目确认环境障碍 | 上段CUA server -10005 / SCStreamErrorDomain -3811；本段无同条件重探 | 无源码归因 | BLOCKED沿用，不把此环境障碍计有效实现失败 |

A1-02没有新增生产FAIL，未触发第二次有效失败停止条件。A2依赖只指已确认读资格、串行写、失败不潜伏、损坏保护、撤销恢复及安全错误诊断的开发基础；不意味着A2清空已有安全保证。A2全清既有DQ仍需实施并独立验证。

## 原生运行版本、视觉和资源释放

官方 `wechatide -c Codex` skill-call，沿已核root skill0.3.11与CLI授权；工程为 `/Users/LXH/claude/CC Helper/miniprogram`，SDK3.18.0。GUI经主理人明确移交。前段最后runtime_info超时保留，本段先evaluate已成功拿到正常总览/无pending/probe，故按新前提继续，未反复登录/索权。

本次`simulator_refresh`只是触发；之后实际ready/writable和todo页面新增 `armUndoTimer` 为function、失败后真实保留重试行为，确认运行的是A1-02逻辑。未冒称刷新回执单独证明构建成功，也未声称有正式二进制包哈希。

原生测试前将4业务键原始存在位/值只留进程内，不读取/输出识别密钥。用7个wx IO函数在外部边界改成合成map，analytics=false，测试写/删不会转发原始存储函数。第2次todo写回调确定失败，业务逻辑未mock。模拟器点击序列不是callMethod/setData替代：查询勾选框→tap→查询undo→tap→新读证据→截图→再查询undo→tap→新读。再次退回/进入todo页确认A/B未完成、生成条已消失。失败后955ms采样确认重试入口仍可见，最终采样距失败5703ms是重试完成后的观察时点，不把它解释为允许5秒后才点击。

QA已通过view_image实际查看3张608×1316实现图（逻辑窗口沿375×721）：

| 实现图 / view | 实际目视 | 结论 |
|---|---|---|
| qa-a1-02-native-failure.png / mp-todo-undo | 失败后撤销条与“撤销”按钮可见，A仍完成、B仍列表；无需重新创建操作 | 局部可见性PASS，状态由同对象新读佐证 |
| qa-a1-02-native-retry-success.png / mp-todo-list | 重试后撤销条消失，今日两条A/B均未完成，按钮未被遮挡 | 局部状态PASS；未做全页视觉还原 |
| qa-a1-02-native-restored.png / project-overview | 回原总览，无临时浮层/弹窗 | 恢复现场PASS |

样式/WXML/令牌未变，沿qa-a1-visual.md的有限视觉依据；未新增原型成对截图，完整还原/窄屏/读屏仍NOT-RUN，不重做无影响设计验证。

收尾`qa-a1-02-native-restore.js`已实际执行：7个wx IO函数逐引用一致，4保护键存在位/原值全部相等，临时app._qaA102删除；写/删未转发真实存储。当前总览app/page loadError=false、writable=true、reloadPending=false、probe=false；所有本席命令已退出、无taskId、无测试IO在途。console error过滤无命中仅说明该过滤结果。**GUI已释放主理人，IDE窗口保留，无Mock/待确认框/本席服务。**

## 冻结与下一责任

- 主报告与原始证据清单：`qa-a1-02-evidence-index.json`（各文件SHA/尺寸/冻结时间）；本段活动日志已停止，不覆盖旧A1文件。
- 只有新增正式测试文件，源码只读；tests/语法及差异检查通过。
- 下一责任：主理人安排A2开发；后续变更仅重跑影响到的AC及对应故障恢复，不将本段绿态推广到未实施内容。项目统一门禁/正确性/安全/测试有效性三审、独立验收仍按任务书执行。
