# DEV-review-20261117-01 验证执行 QA-B2-01

执行人 QA「测得全」`/root/qa_review_intake`；2026-11-17，Asia/Shanghai。`fix_attempt_id=B-01`，派发dispatch-qa-b2.md、T-review-001 B2、D-220。**本段结论 FAIL：真实九格导出内容放大裁切（BUG-review-016），B2不能交为开发完成。** Node新增28项和影响138项通过，真实逐格执行/汇总子断言通过；不能覆盖真实成品失败。新BUG编号不重置本批共享导出/裁切链有效回归次数。

## 基线、范围与方法

- 生产只读；新增正式 `miniprogram/tests/review-b2-collage.test.js`，仅写qa-b2-*测试工具/证据。没有修改既有断言/业务预期、Git index、提交/push/reset/stash；N=2，无后代。QA-impact/B1已冻结，不重做或改写历史。
- 输入35生产文件聚合 `0f292d12505d27e9d33fdd26e01ea2354186b0fe631e8eab6c529e9ac4eee05b`，原435可执行输入聚合 `ae076b75efaf0aff0be60e7b43629d12f24139c725d0b42ba373778c186423fe`。进入时核验通过，退出再次官方baseline_manifest.py核验35/435均无变化，见qa-b2-baseline-verify.json。
- 新436输入 `qa-b2-output-baseline.json=70098c53c72d06fce85fe5290f7df4c4b00beea662eb26afaa330f9ba49033d2`；新增仅上述测试，清单/差异见qa-b2-input-files.json、qa-b2-input-diff.json；稳定测试副本qa-b2-test-frozen.js.txt。35文件范围沿作者manifest，实际本段生产改动为collage.js/wxml、kit-img.js、i18n。
- 预期独立来自architecture v2.1 §3.7/§3.9 IF-project-08、F04 AC02–05/B2–B8、F02 AC04、qa-intake TC012–015。几何期望用显式独立例子给出；准确8001由4000+4001构成，补作者标题8001但实际8010的缺口。
- Node v22.22.3，真实页面onPick/getImageInfo/decode/plan/draw/export方法和kit-img调用，仅wx IO与Canvas边界替身。不替身业务函数；回调屏障命中导出/保存分支。Node不能证明Canvas平台像素；shared-export的入参检查不能代替产物正确性，见BUG台账T01。
- 原生CLI skill0.3.11/Codex，实际项目 `/Users/LXH/claude/CC Helper/miniprogram`，SDK3.18.0，375×721/DPR3。status确认登录未过期、version equal；GUI由主理人独占移交。当前新页面可query/tap，旧超时未复现；没有同条件反复reLaunch。导航只作测试准备，不作为目录入口验证。
- 选图使用4个自有USER_DATA_PATH合成PNG；真实元素点击onPick/onExport。wx.chooseMedia与saveImageToPhotosAlbum为外部边界替身；Canvas/createImage、实际canvasToTempFilePath、stat/readFile真实执行。第二次导出增加只读getImageData采样。没有setData/callMethod替代业务入口，没有真实相册写入/业务storage改动。

## TC/AC/平台风险回链

Node统一证据qa-b2-node-run1.log/json：28 PASS，exit0；影响证据qa-b2-impact-run1.log/json：B1 22+kit116=138 PASS，exit0。每个原生命令同名stdout/stderr/run.json保存参数、时点、退出码；仅工具exit0不算业务通过。

| AC / IF / P | TC及检查 | 证据 | 结果 / 范围 |
|---|---|---|---|
| F04 AC03/B4；CR012 | TC012-01/02：ABC调为CA，plan/preview/export同序；pending decode移删后不复活 | formal01/02；control-order；作者两stitch PNG本席目视及hash复核 | PASS Node；作者内容复核PASS；本席最终WXML真实stitch操作NOT-RUN |
| F04 AC04/B7/异常；IF08 | TC012-03/04/05：单图允许/删完重选、解码失败禁导出、13→20时chooser只余7且硬截断 | formal03–05 | PASS Node；原生20上限/失效/单图NOT-RUN |
| CR013 / F04间距 | TC013 0/10/20/40：两高100，第二top100+gap，总200+gap | formal06–09；control-gap对非0三例全部杀死 | PASS Node；本席原生间距NOT-RUN |
| CR014 / F04 B5/B6 AC04/05；KIT-P03/P06 | TC014-01/02/03：1000→640全坐标0.64，非方/宽50；精确8000输出640×5120，8001拦截 | formal10–13；control-scale | PASS Node几何；真实grid成品FAIL见下，本席大图/高边界原生NOT-RUN |
| CR015 / F04 AC02/B3 | TC015-01/02：普通第1/3格失败仍9尝试；全成9/0、全败0/9；一次汇总、不自动重存 | formal14–17；control-continuation；grid-result/native-grid | PASS Node；原生第3格普通失败9次真实导出/9次相册替身、8/1汇总及逐格原因PASS。图像内容仍FAIL |
| F04 B2 AC05；CR014/015 / IF08 / KIT-P03/P06 | TC015-N01：G301×181余数切图，9个PNG尺寸/像素/角标与源crop核对 | grid-files；artifact-grid-1..9；grid-artifact-checks；grid-reassembled/contact；diagnostic-* | **FAIL BUG016**：物理尺寸正确，内容放大裁切。导出前Canvas顶行红22→PNG55，重复字节相同 |
| CR015 / IF08 / F02 AC04；KIT-P02/P08 | TC015-03/04：导出失败不调相册且继续；第3权限拒绝2saved/1failed/6unattempted；一次设置modal，确认后才openSetting | formal18/19 | PASS Node；原生权限出口/真实系统授权NOT-RUN，不能自动填N/A |
| CR015 / IF08 | TC015-05/06/07：在途save串行、固定输入/规格；锁各控制/重复导出；卸载后迟到不存 | formal20–22 | PASS Node；本席原生loading瞬态/批次交错NOT-RUN |
| F04 B2；KIT-P03/P06 | TC015-08：4000×3000和8192×4096格子覆盖原角，缩放源矩形与预览恢复 | formal23/24 | PASS Node；真实大图/内存NOT-RUN。大图输入本地已准备但未注入成功，不计运行覆盖 |
| 共享kit-img影响 / IF08 | jpg/png/webp尺寸显式传参；QR290×290成品请求后恢复300预览；B1压缩/resize/watermark | formal25–28；impact138 | PASS受控Node；像素语义盲区已被真实grid揭示。B1历史实物证据不能自动转用于变化的共享helper；修后必须重核原生成品 |
| mp-kit-collage / LAY/CT | 最终grid截图所见预览/选择/8-1汇总/原因；作者stitch文件复核 | qa-b2-visual.md | 子项PASS；完整同状态原型配对和最终stitch操作尺寸NOT-RUN |

## 断言区分力和改动覆盖

- `qa-b2-negative-control.cjs`仅在Node内存加载阶段做4个定向逆改，不写生产：gap固定0令TC013的10/20/40三个红（0例仍绿）；宽度漏乘scale令TC014-01红；普通错误提前finish令两个第1/3失败用例红；move不写新序令TC012-01红。4次进程exit1，日志保留，命中目标有明确输出，不是语法失败。不是全量变异，不加到166个独立测试总数。
- 原qa-intake红例保留；本段用独立测试回链12–15，不改旧红记录。没有把作者20与QA28相加。

| 实际diff | 已执行覆盖 | 关键余项/结论 |
|---|---|---|
| collage.js有序源/迟到解码/间距/统一缩放 | TC012/013/014及4逆改 | Node PASS；最终stitch真实操作待修复后继续 |
| collage.js九格snapshot/串行/错误汇总/恢复 | TC015所有Node；真实第3普通失败、预览/结果与重复最小诊断 | 流程子断言PASS；真实导出内容FAIL |
| collage.wxml缩略/44px/选中/disabled/进度结果 | Node状态；真实grid元素及最终截图 | grid可见状态PASS；stitch/权限/热区完整检查NOT-RUN |
| kit-img.exportCanvas显式源/dest范围 | 三格式、QR/B1/kit影响；原生9格文件和调用前像素 | **FAIL核心成品**；不能只用尺寸数值检查作正确性证明；交审C复核测试预期 |
| i18n新增进度/逐格/汇总/未尝试 | Node所有错误类；真实中文8/1和格3原因 | 当前所测PASS；全语言视觉NOT-RUN |

## 缺陷、停止范围与计数

BUG-review-016完整复现/源测试版本/责任人与回归条件见qa-b2-bugs.md。2026-11-17约12:15首次真实成品不符，12:18–12:19限定重复证实。主理人明确要求完成最小反例与安全恢复后交回mini修，不再扩测同因产物。

- 实现失败：BUG016 1组有效失败，关联B-01，计数由主理人结算。测试结果记录FAIL，非工具BLOCKED或缺附件。
- 环境问题：首次7图evaluate HTTP500，检查无副作用，减小参数成功；不计产品失败。精确500原因/上限未知。先前作者元素超时在本次新前置恢复，无需用户排查登录。
- 测试方法边界：第一次本地逐像素重组断言红是有效业务发现；Node Canvas替身不能模拟平台裁切。shared export当前物理width传参断言不能等价正确像素，后续按官方契约/实物证据独立审查，不偷偷改绿。
- 明确NOT-RUN：本席最终stitch真实调序/删/间距与8000/8001、4000×3000原生；原生权限拒绝/设置出口、真实相册/真机、大图内存；共享B1新helper原生影响；完整同状态视觉配对。没有延期后宣称通过、没有启动③独立验收或全项目907/全量门禁。

## 恢复与冻结

`qa-b2-restore.stdout`：chooseMedia/canvasToTempFilePath/saveImageToPhotosAlbum逐引用恢复true；A/B/C/G四个精确USER_DATA_PATH文件删除且access=false；probe删除；exporting=false；无业务storage写。未成功注入的L/T0/T1在fixture-check已确认不存在。18个http://tmp产物清单保留，沿已知平台unlink拒绝边界由平台回收，本席没有绕路径删除或声称已清理。

`qa-b2-released.stdout`：回overview、pageCount1、probeNames空、loadError=false；无在途CLI/Node或本席浏览器。IDE保持开启，不清理他人栈。GUI释放给主理人；证据索引/manifest冻结后停止本席写入。源35/原输入435退出核验不变，新436与证据manifest可由包脚本复算。下一棒mini修BUG016→本席或指定QA重放原反例/影响面；当前不交为开发完成，审C仍需独立复核。
