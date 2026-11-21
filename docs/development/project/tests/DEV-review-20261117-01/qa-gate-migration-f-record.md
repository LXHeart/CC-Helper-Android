# DEV-review-20261117-01 / PROJECT-GATES-02-F18

2026-11-17 Asia/Shanghai，QA「测得全」`/root/qa_review_intake`；有限段1读取资格夹具迁移。**本段18/18 PASS；全项目门禁仍未通过。** 原18条失败保留，完成实际原check重跑；不是用独立track诊断替代业务用例。未执行段2、段3或UX独立原生验收。

范围与依据：dispatch-qa-project-migration.md段1；原qa-project-classification.md F18；architecture v2.1 IF05（真实读成功建立资格）、IF03维护准入与内部提醒写。只修改 `tools/minicheck.js` 的18项前置及必要同文件等待/读取辅助。生产、正式test文件、9项静态守卫、变异锚、数字文档均未改。N=2，无再委派、无GUI、无服务操作。外部wx IO在内存中替代，真实storage.load、队列、可写资格、track、alerts、页面代码运行；既有识别网络/系统回调同步替身保留，不能证明真实授权/网络。

## 基线与具体改动

- 输入生产36：`mini-ux-source-baseline.json`，聚合 `0abc14af62bdfb494562d37f642a04a7b6c86cde2c0e911e72940b25c85936b8`，收尾逐文件一致。
- 输入执行436：`mini-ux-output-baseline.json`，聚合 `643a90b09f4205302a166ec30fd0a72af1b34abe59302123e7ee59e247b51002`。
- 本段440文件输入 `qa-gate-migration-f-input-baseline.json` 聚合 `61e3a71069c8ed0ca46aa77546349370a7df1155fc9df87e6e7e5916fd7edcd5`，加入必要冻结规范，排除root持续活动记录。输出440聚合 `89889db6f52f1b6ce93b8731478f22704f724b942a8be60601d1564b2b9bcfb7`；仅tools/minicheck.js变化。
- 输出兼容436执行清单：`qa-gate-migration-f-executable-baseline.json`，聚合 `622eff1a53375dc18db5f2f1a650b28c55cea7c818854c07dbfeb4c1540b8cdb`。
- minicheck原文件SHA `ecab46514ce77a34f898c9f9ac8ce5962782182c4f4196efd3b36b9af447b8d8`；最终SHA `24887cf8781f51f887df1a4d4e573fabb867d576d8b7386909cabd0344e67201`。原副本before-minicheck.js，最终副本output-minicheck.js，增量incremental.patch，均以qa-gate-migration-f-为前缀。

| 改动 | 独立依据 / 保留内容 | 验证 |
|---|---|---|
| 18条改为await真实load | 原core.setDB/手动ready只设置内存；IF05要求读取结果及资格。外部store写入原fixture，异步getStorage/getStorageInfo提供实际数据。没有stub canWrite、没有直接设置readState。 | 原18实际重跑PASS，原载荷/分类/次数/回填/重复终局断言全部保留。 |
| 页面夹具按需prepareRead/disposeRead | 仅F18调用新方法；旧夹具其他调用保持。读取资格与手动页面ready分开；结束通过生产队列的无副作用任务等待内部写完成，再恢复wx。 | 原170个非目标check主体逐字一致；完整首轮未新增其他业务红。 |
| check支持等待Promise，文件局部async包裹 | 必须等真实storage.load后才断言；原同步检查顺序和计数保持。没有全局并发队列、没有跳过正式门禁的环境开关。 | runner隔离自检同步/异步成功、同步/异步失败和空值拒绝；最终5个探针按预期2成功/3失败，辅助自检exit0。 |
| 未就绪/读取失败负控 | 有合法内存也不能替代读资格；已有主键读取失败不能冒充缺键。 | initializing和ioError各验证0普通/强制事件、0终局/归档、commit拒绝且apply不执行、save/prefs拒绝、外部0写且原文不变；真正重读后各恢复1事件/1终局且重复0。 |

`qa-gate-migration-f-preservation.json`：逆向去掉仅许可的await/seed/dispose/try辅助后，18个原check完整主体与原件相同；其中**113个原assert调用点**保留（静态调用点数，不冒充循环展开后的执行断言数）。其余170个原check主体字节一致。新增负控在已有开关/未就绪check内执行，不增加门禁检查项数。

## 原18逐项回链

方法统一为Node v22.22.3/npm10.9.8；真实生产代码+内存wx IO。每项原FAIL位置、完整名称、首次完整运行及最终定向运行PASS行号见 `qa-gate-migration-f-results.json`。原结果来自 `qa-project-minicheck-run1.stdout`，不覆盖。

| TC / 初红序号 | 原业务要求 | 最终结果 |
|---|---|---|
| TC-F18-01 / 6 | 埋点载荷隐私/值域/布尔null纪律，DoD35 | PASS |
| TC-F18-02 / 7 | analytics开关/force唯一例外/device未就绪；新增读资格负控 | PASS |
| TC-F18-03 / 8 | home_view就绪渲染后恰好一次，DoD47 | PASS |
| TC-F18-04 / 9 | 终局恰好一次/归档排除/默认折叠，DoD16/37 | PASS |
| TC-F18-05 / 10 | item_count/home三态剔除示例，DoD42 | PASS |
| TC-F18-06 / 12 | OCR选图压缩回填及事件1次，DoD99/100 | PASS |
| TC-F18-07 / 13 | add_fail具体fail_field，PRD12 | PASS |
| TC-F18-08 / 14 | 无效日期detail_view不报remaining_days | PASS |
| TC-F18-09 / 15 | 识别失败原因/浮层/隐私和1次事件，DoD104 | PASS |
| TC-F18-10 / 16 | 语音空文本empty区别error | PASS |
| TC-F18-11 / 17 | OCR空文本事件及empty | PASS |
| TC-F18-12 / 18 | no_key事件，且不申请麦克风 | PASS |
| TC-F18-13 / 19 | home_view含unread_count | PASS |
| TC-F18-14 / 20 | 抽取失败规则兜底、结算1次/实际filled数 | PASS |
| TC-F18-15 / 21 | 主路径优先、一次回填、事件1次 | PASS |
| TC-F18-16 / 22 | 规则no_field且保留手填值 | PASS |
| TC-F18-17 / 25 | 体重示例前置/无key不启动/拒绝授权 | PASS |
| TC-F18-18 / 26 | 体重核对原文/理解结果/换算/回退/错误/越界 | PASS |

## 真实运行与辅助修正

每个run的完整命令、cwd、起止+08:00、PID、工具SHA和child退出码在 `.json`，原始未截断stdout/stderr在同名文件。本段目录与文件前缀均为qa-gate-migration-f-。

| run | 时间 | 实际结果 / 采用身份 |
|---|---|---|
| minicheck-run1 | 14:11:55–14:12:35 | `node tools/minicheck.js` exit1，188检查=176 PASS/12 FAIL；F18全PASS，2负控PASS。工具SHA f46615a0…，run1-minicheck.js及incremental-run1.patch保留实际版本。 |
| runner-probe-red | 14:13:51–14:13:52 | 辅助自检exit1：最初finish(error)按真值判断，Promise.reject(undefined)被误当成功；2个应失败被记录，第三个未记录。属于本席新增测试运行辅助缺陷，非生产。原红stdout/stderr保留。 |
| runner-probe-green | 14:14:11–14:14:12 | 修为单独rejected标志后exit0，5个模拟check中恰好3预期失败，异步顺序正确。最终工具SHA24887cf8…；未吞空值异常。 |
| selected-final | 14:14:48–14:14:49 | 最终工具中原18check全部实际重跑，exit0、18 PASS/0 FAIL、显式排除170项。独立证据runner只在内存加入名称选择及18/170计数完整性检查，正式minicheck无过滤。**这是最终F18结果，不是整个minicheck通过。** |
| syntax-final / diff-check-final | 14:16:35–14:16:36 | `node --check tools/minicheck.js` / `git diff --check -- tools/minicheck.js`均exit0。 |

最终只改错误报告辅助及夹具说明后，原18再次运行；未把旧版本完整188结果宣称为最终版整闸复跑。后续最终统一门槛仍需主理人按计划执行。完整run中12红是本段未授权的9静态形状、2数字/依赖、1 UX-A21 overview解析误报；image/A21 collage的原红消失是mini已有UX源修的静态观察，正式独立GUI尚NOT-RUN。selfcheck的已知prototype VM诊断仍在stderr保留，不隐去。

改写准备脚本首次按含“→”的短名称定位失败，AssertionError发生于落盘前；重新按原guard行读取完整名称后才写文件。此属本席方法错误，无生产/工具中间损坏，无门禁结果计数。外部429旧现场按主理人消息保留，未启动其他席探测。

## 结论与切片交接

本段F18完成PASS；无新生产BUG。自修runner辅助红例与最终结果供审C独立复核，本席不自称已认可。原18初红是资格夹具不满足当前契约；没有修改业务期望、降低次数或删除隐私/回填断言。工程总体仍FAIL，9静态/数字/13锚及UX独立验证按后段授权处理。

基线核验见baseline-verification.json；自有根/子PID均退出、无running metadata见release.json。没有GUI操作权、未启动/停止服务，外部IO仅进程内模拟，无真实相册/网络副作用。无提交、暂存、reset或回退他方内容。证据索引和manifest冻结后停止写入，交主理人消费后决定下一段。
