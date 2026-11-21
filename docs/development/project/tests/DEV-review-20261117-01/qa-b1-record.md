# DEV-review-20261117-01 验证执行 QA-B1-01

执行人：QA「测得全」`/root/qa_review_intake`；日期2026-11-17，时区Asia/Shanghai。阶段：B1独立定向验证；`fix_attempt_id=B-01`，关联 `BUG-review-011 / TC-review-011 / T-review-001 B1 / D-220`。本段核心压缩行为及模拟器成品证据通过，未确认生产FAIL；平台/完整视觉范围仍为部分验证，不能据此宣称全项目开发完成或关闭全部KIT风险。QA-impact-01已经冻结，不重复执行或改写其结论。

## 基线与方法

- 项目根 `/Users/LXH/claude/CC Helper`；包根 `/Users/LXH/.codex/skills/fused-mp-dev-team`，沿testing/documents/runtime/wechatide/delivery/visual规范；总并发N=2，无后代派发。
- 生产32文件 `mini-b1-source-baseline.json`：`8601da7c699890cf9a0e63a95bfd9109abe64ab86f303222b4aca7f74c85fcc0`，进入/恢复/冻结均通过官方manifest工具核验。作者3文件增量为img.js/img.wxml/i18n；生产只读。
- 原434输入 `qa-impact-output-baseline.json=e90e52f4…` 全部未变，仅新增正式 `miniprogram/tests/review-b1-compression.test.js`。当前435文件 `qa-b1-output-baseline.json=47a8f2b31872e2d39b2e1ea72b4405f8c1f3b90c9869c9cb6f8cf97b23b99436`，与主理人中断快照一致。明确范围/执行命令见 `qa-b1-input-files.json`、`qa-b1-static-checks.json`、`qa-b1-baseline-verify.json`；差异见 `qa-b1-input-diff.json`；新测试稳定副本 `qa-b1-test-frozen.js.txt`。
- 独立预期：architecture v2.1 §3.7:99、IF-project-08 v1；kit F-03 AC01/02、B2/B3/B8，F-02 AC03，qa-intake TC011及KIT-P01，T-review-001:44。原型/设计按qa-b1-visual.md；没有从生产公式计算expected。
- Node v22.22.3，本地页面/kit-img真实实现，仅wx IO/Canvas边界替身。正式测试经onPick→getImageInfo→decode→draw建立图像，未直接Mock业务压缩/保存函数；受控字节不冒称真实JPEG曲线。异步分支以暂存wx回调形成交错，断言命中export/measure计数。
- 原生：wechatide CLI skill0.3.11、client Codex、项目实际miniprogram目录，登录未过期、版本equal、CLI不需token；SDK3.18.0、375×721/DPR3。查询实际按钮后tap/input走真实事件。chooseMedia仅返回合成输入，saveImageToPhotosAlbum为记录path/成功回调替身；canvasToTempFilePath/getFileInfo为转调真实API的记录包装（故障场景另标）。无业务storage操作、无真实识别网络/密钥。
- 首次实际页为overview，重新navigateTo准备img页；不把深链准备当目录入口验证。初始函数toString检验未命中不是构建一致性证明：运行加载通过新增字段/真实控件、压缩产物状态与实际路径行为确认；本地生产manifest固定。无单独编译成功日志，不把refresh回执当构建成功。

## TC/AC/P 回链

下表Node证据统一为 `qa-b1-node-run1.log/json`（22/22、exit0），测试版本为上述435；原生调用各有同名 `.stdout/.stderr/.run.json`，含完整参数/时间/退出码。

| AC/IF/P | TC-ID / 方法 | 实际断言与结果 | 原始证据 | 状态/边界 |
|---|---|---|---|---|
| IF08 / TC011原反例 | TC-review-011-01；Node，旧源码与现源码同探针 | 0.9/0.75=600KB，0.6=180KB；旧测0.6却存0.9、tries0；现3次后存0.6，保存前重测，无新导出 | qa-b1-counterexample-before.log/json exit1；after.log/json exit0；formal #1 | PASS；原红保留，旧源为mini-b1-before，不覆盖生产 |
| F03-AC01/B3 / KIT-P01 | TC011-N01；真实Canvas/文件读回+元素tap | 200KB→36089 bytes、256×192、q0.9、tries1，显示35.3KB；fs.stat/readFile与本地sips复核；保存前重测同path，相册边界收到该path，exports仍1 | result-200、file-200、save-control、save-200、save-200-state；artifact-200.jpg/native-200.png | PASS；相册为替身，不证明系统相册落地/授权 |
| F03-AC02/B2/B3、F02-AC03 | TC-review-011-02/03；TC011-N02 | Node五次选最小而非最后文件；204801 bytes不能舍入达标。真实10KB五档36089/24282/19393/16600/12057，显示11.8KB、5次及建议，未报成功 | formal #2–3；result-10；file10-run2；artifact-10.jpg/native-10.png | PASS；原生低目标10KB为达不到分支，固定200KB反例由Node覆盖 |
| F03-B8 / IF08 计量失败 | TC-review-011-04/05；TC011-N04 | 0/负/NaN/Infinity/字符串及export/read fail不出0KB或可保存结果；真实tap注入getFileInfo fail命中1，保源图、actual=null、错误明确、按钮disabled；恢复后真实重压得到36089 bytes | formal #4–10；fault-run2-state、error-run2-wxml、native-error-run2.png、native-restore.measures[1] | PASS；原生故障由外部IO注入，Canvas仍真实 |
| IF08 参数/换图失效 | TC-review-011-06/09；TC011-N03/N06 | 目标变化清结果和实际值、旧路径不再可保存；非法目标不导出；原生input10后result=null、保存disabled，重选后保已解码源且无旧结果 | formal #11/#14；target-invalidated、invalidated-save-control、repick-state | PASS；原生重选同一合成输入，异图/迟到解码由Node验证 |
| IF08 迟到/重复 | TC-review-011-07/08/10/12 | 在途导出后改目标：迟到文件被丢弃；新测量先回、旧后回不能覆盖；连续tap仅一管线、下一次计数重置；保存测量期间卸载不进相册 | formal #12–15/#18 | PASS（Node回调屏障）；真机时序未验 |
| IF08 文件失效/恢复 | TC-review-011-11；TC011-N05 | Node真实外部Map移除/改字节后保存0、保源图并可重压。原生对已测path注入保存前read fail，保存tap后提示重压、清result、saves0、saving=false | formal #16–17；save-fault-enable/tap/state | PASS（逻辑与原生IO失败分支）；物理删tmp测试受拒，见工具边界 |
| F02错误分类/同页消费者 | TC-review-011-13/14 | 权限拒绝modal与系统失败toast分离，保结果、不重导出；resize/watermark沿kit-img导出/保存 | formal #19–22；qa-b1-kit-impact 116/116 | PASS（Node）；系统真实授权、其他工具原生未验 |
| mp-kit-img / 本轮可见反馈 | TC011-V01/V02/V03 | 同源200/10结果、实测值/目标/次数/建议可见；错误源预览保留且禁保存 | qa-b1-visual.md及3原生截图、2原型截图、2成品JPEG，QA实际打开 | PASS（状态可见性）；完整设计等同/滚动/吸底未验 |
| KIT-P03/P06适用图片平台边界 | TC011-P02 | 本次256×192真实成品宽高、四角、预览与导出均已看；4000×3000、大图内存、真机时序未执行 | 真实成品/尺寸检查；architecture:133 | 部分PASS；大图/真机 NOT-RUN，不关闭整条平台风险 |

注意：真实测得文件路径见JSON原件；省略正文长path不影响对应关系。所有被引用图像已由QA通过view_image读取；两JPEG从运行时readFile取回原字节，不是截图裁剪或生成的新图。`qa-b1-artifact-checks.json`记录独立sips尺寸、字节和摘要：200KB成品36089 bytes / SHA256 5d814c64…；10KB成品12057 bytes / 436c701f…。

## 改动覆盖

| 实际改动 / 风险 | 独立验证 | 当前结果与缺口 |
|---|---|---|
| img.js 压缩结果绑定path/bytes/width/height/quality/tries/generation | Node01–12；N01–N06；原红→绿；真实Canvas字节与same-path保存 | 22项含核心/异常均PASS；真实相册写入未验 |
| img.js 共享选图/解码/临时输出生命周期 | Node09/10/12/14；原生重新选择；kit116影响回归 | PASS所测行为；平台tmp物理清理受限，不能称清理完成 |
| img.wxml 新按钮disabled/loading/resultPath预览/错误 | 查询实际outerWxml，精确selector `.card > .hint + button.btn-ghost` 唯一命中“试压一次”并disabled=false；input、保存tap和结果图 | 真实绑定已触发生产Canvas；原生未测所有loading瞬态，完整视觉差异保留 |
| i18n 计量失败/重压/结果/迭代文案 | 原生成功/未达标/错误截图、Node状态断言；原型参考 | 中文可见反馈PASS；未扩全语言视觉 |
| 新增正式review-b1-compression.test.js | 自身22个例实跑、明确fault hit/回调交错、历史源码同反例识别回归 | PASS；不自称审C已认可；无既有测试删除/弱化 |

本次未改旧业务预期。新增测试原读写前置经过实际onPick/decode，不用imageReady假值绕过正式用例；单独历史反例为兼容旧source，显式准备同图像前置并固定imageReady，仅对保存错误作同反例比较。Node期望字节/quality/path由独立fixture常数给出。新正式测试的22例不与作者33相加称独立覆盖；kit116为QA自己本次执行，不引用作者绿数代替。

## 工具错误、缺陷台账与限制

| ID / 分类 | 事实与证据 | 处理及状态 |
|---|---|---|
| BUG-review-011 / 生产原缺陷 | 旧source测q0.6却新导出q0.9保存，tries0 | B-01当前同反例绿+真实文件与相册边界一致；QA核心回归PASS，正式关闭归审查/裁决 |
| QA-B1-M01 / 方法失误 | 首当前页实际overview，查询img.onSave.toString导致undefined；一次未引号的?URL被zsh拒；没有依此判业务FAIL | 实际核页后正确navigate/action与引用URL；原错误记录保留。原导航错误未发CLI，无副作用 |
| QA-B1-M02 / 自动重载与批处理错误 | 写入miniprogram新test后页面回overview、probe消失；11:16–11:18后续命令仍按img执行，累计no element/undefined工具错误；qa-b1-reload-state明确overview/pageCount1/sourceExists=true | 属测试环境/方法失败，不是产品。先固定测试文件，再恢复同合成source/probe；有效run2完成负例。原输出不改绿。之后批命令fail-fast |
| QA-B1-E01 / 平台限制 | `unlinkSync(http://tmp/…)` 返回permission denied（11:21，qa-b1-retry-run2-and-expire）；前置重新压缩确有文件，删除未完成 | 不绕路径强删。Node缺文件/内容变化+原生getFileInfo fail覆盖拒保存逻辑；不能声称物理失效或tmp清理已PASS。七运行时临时路径列恢复回执，交平台回收 |
| QA-B1-E02 / 原型工具 | 默认Playwright headless shell缺失（最初终端报错已见，独立日志未存）；实际有Chrome；旧.phone选择器超时exit1 | 正确pg-kit容器+已安装Chrome取得200/10配对，pair-run2 exit0。未装依赖；原prototype-pair.log保留失败 |
| QA-B1-E03 / 服务429 | 11:28前席位429中断，主理人冻结现场；用户明确继续后仅复核现有证据/补原型/记录 | root-b1-1128-checkpoint.md。测试与GUI完成事实未重跑；不计实现失败 |

有一张错误命名的 `qa-b1-native-error.png` 实为重载后的无关总览截图，未读取/不作为业务证据，为避免保留无关业务画面已删除；其CLI生成回执保留并在此作废。有效错误截图为 `qa-b1-native-error-run2.png`。首次file-10失败后解析脚本KeyError为QA方法错误，没有输出成品；有效10KB文件来自file10-run2。

结果边界：真机/真实相册落地、系统权限弹窗、4000×3000内存、完整布局滚动/吸底、实际平台tmp回收仍NOT-RUN/BLOCKED（按上述具体项），不是N/A。没有本批console/network清洁性结论；不因小图通过关闭全平台红项。只读/本地纯处理由源码及既有kit门槛支持，未扩网络链路。

## 执行、计数和下一步

- `qa-b1-node-run1`：2026-11-17 11:16:50+08:00，22 PASS / 0 FAIL / 0 SKIP / 0 CANCEL，exit0。
- `qa-b1-kit-impact`：11:26:04–11:26:05，116 PASS / 0 FAIL / 0 SKIP / 0 CANCEL，exit0。总计本段不同自动测试138项通过，不重复累加作者/重复执行/诊断断言。
- 独立历史反例 before exit1、after exit0（同名metadata记录精确时间）；属于原缺陷复现，不是本次修复有效失败。
- CLI各次真实命令/时点/退出码见 `.run.json`，失败payload见同名stdout；相册/文件故障注入和正常Canvas调用分列。原生不以工具exit0单独判PASS，而据紧接状态、同文件新读、图像和保存记录。
- 生产有效修复回归失败增量=0；`fix_attempt_id=B-01`。本段核心TC011/授权子集已具备Node与真实成品证据；本周期总门禁、完整平台及视觉边界未完成，不作全量IS_PASS。审C仍须独立复核新测试与方法。
- 下一动作：主理人消费本报告/索引，将B1核心证据与保留范围汇入handoff，推进B2；全项目test/门禁按原后续派发统一执行。本段没有重跑907/全量变异、没有启动③验收/发布。

## 冻结、现场及释放

生产manifest及435输入的机械验证见qa-b1-baseline-verify.json，冻结输出可复算：`python3 /Users/LXH/.codex/skills/fused-mp-dev-team/scripts/baseline_manifest.py --root '/Users/LXH/claude/CC Helper' --verify docs/development/project/tests/DEV-review-20261117-01/qa-b1-output-baseline.json`。证据清单/摘要见qa-b1-evidence-index.json及qa-b1-evidence-baseline.json；原始文件稳定后冻结，不纳入仍编辑的共识/handoff。

11:25恢复：qa-b1-native-restore.stdout逐引用确认chooseMedia/saveImageToPhotosAlbum/canvasToTempFilePath/getFileInfo四项恢复true；唯一USER_DATA_PATH合成输入已删除、__qaB1已删除，storageTouched=false，picking/compressing/saving=false。navigateBack后overview/pageCount1，sourceExists=false/probe=false。主理人11:28只读复查同态。429恢复后本席未再操作微信，沿有效回执，不重复清理。七个已登记http://tmp原生临时文件因平台删除权限仍留待平台回收，未承诺已删除；首轮重载前临时路径也只由平台管理。

无未知业务写入/弹窗/相册实际写入。GUI现在释放给主理人，IDE窗口保留；Node测试已退出，原型独立headless浏览器finally关闭，无本段CLI/Node/原型在途进程。没有提交/push/reset/stash或改index。报告和证据索引冻结后停止本席写入。
