# QA B1及全量失败归因派发准备（主理人）

本文件是就绪准备，不是执行授权；实际派发时主理人提供最新作者交付基线和GUI移交。周期DEV-review-20261117-01，D-220/D-221，N=2含root，全树唯一子席，不再委派。项目/包根和职责沿dispatch-qa.md。你不是代码库唯一工作者，保留他方修改，不提交/push/reset/stash。

## 第一自然段：全量16条失败的归因与有据处理

root机械执行既定npm test，907项891过16红，输入434文件基线root-b1-partial-0948-input-baseline.json（de0c26aa），日志root-b1-partial-0948-npm.log/metadata npm-run.json，完整失败段root-b1-partial-0948-failures.json。原失败文件名单：cr005-save-reentry6、cr011-date-clear-locate2、cr013-form-mode1、r001-recorder-listeners1、review-a1-storage1、t-expiry-001-continuity5。文件旧CR编号不自动等于本轮CR编号。

QA先读原失败及受影响夹具/调用链，按独立AC/IF判源码错误、夹具不满足新读取资格、历史错误预期或方法问题，不预设均为夹具。正式tests/相关工具归QA，生产源码只读；必要修正给mini。每处预期/夹具迁移记录原→新→契约/需求依据→原红例→实际验证。保留业务守恒/新读取/失败重试断言，禁止仅放宽计数或删负例换绿。若产品FAIL，给最小反例、基线、调用链和安全交接；同因暂停，独立项可完成后释放。到明确归因及可执行路由即交检查点，不无限扩测。

## 第二自然段：B1独立回归

实际送验后核作者manifest/diff（生产img.js/img.wxml/必要i18n等，以最终回执为准）。只在真实交付基线上执行TC-review-011、kit F03 AC01/02/B2/B3/B8和F02 AC03、IF08；原审查/qa-intake原件只读，不覆盖旧探针日志。关键判据：保存被测path、真实字节与显示相符、最多5次、测量失败不当0KB、换图/改目标/迟到回调/路径失效正确、保预览且禁过期保存。受控600/180KB只证算法，另要真实canvas文件字节和实际保存调用路径证据。作者探针不代替独立测试。

原生操作需root明确GUI交接；CLI /usr/local/bin/wechatide -c Codex、--skill-version 0.3.11；实际项目/Users/LXH/claude/CC Helper/miniprogram。按当前真实页面/控件操作，不改变AppID。保护用户数据不输出密钥/身份，记录外部wx替身和真实canvas/文件/相册边界，结束恢复并释放。已知CUA -3811/-10005、CLI空串input -32602/min1不重复同条件探测。仍不能完成的原生/真机证据明确保留。

QA结果及方法证据写qa-b1-*、qa-impact-*；作者/初始/其他周期报告只读。到本段自然检查点回传，不自行扩B2或启动全量变异/独立验收。项目最终门禁需待B1/B2及已知16红就绪后统一按已定顺序运行，当前root诊断不冒称终态PASS。


## B1 原生接续新增事实（10:48完整日志校正）

作者mini-b1-receipt.md已冻结，源码32变更文件mini-b1-source-baseline.json=8601da7c…，实际完整输入434文件mini-b1-source-tests-baseline.json=de0c26aa…（QA影响段修改测试后以QA新清单为准）。33专项/116kit是作者证据，不代QA。

完整原生时间线：10:03长脚本超时；10:24大载荷500；10:26probe=false后，小载荷mini-b1-source-run3.jpg（40809字节、256×192）通过mini-b1-native-fixture-run2.js+source-args-run3.json成功建立wx外部夹具。10:27选择按钮真实tap后imageReady=true、canvas256×192；target和compress元素回执成功但导出计数后来仍0，未取得结果。必须核实际按钮选择器/禁用状态，不能只沿用回执当业务成功。500自身是否产生副作用未证实，完整勘误root-b1-native-timeline-correction.md。

root10:44已逐引用恢复3wx函数、删唯一合成图及__miniB1，当前空img页。实际GUI交接时需先核状态；无需重放大图载荷或长段生成图脚本，既有小图路径曾成功但不能保证当前。小图源只是输入，必须导出真实生产canvas新文件，再读实测bytes/尺寸/保存接口path。wx.saveImageToPhotosAlbum如替身必须明确不等于真实相册落地。任何工具超时/500先查询已产生状态，勿盲重试。
