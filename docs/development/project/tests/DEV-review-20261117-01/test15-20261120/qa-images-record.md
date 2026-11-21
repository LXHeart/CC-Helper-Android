# DEV-review-20261117-01 验证执行 TEST15-IMAGES-FIX-01

日期/执行人：2026-11-20，② QA /root/qa_test15_intake；阶段：图片增量及影响回归。派发 `docs/development/project/tasks/T-review-001-test15-qa-images-dispatch.md`，D223/N=2含root，未再委派。只验kit-001/kit-002与实际影响；生产/需求/独立测试资料只读，QA仅改正式相关测试及本目录qa-images-*。本次必需开发验证完成，两个BUG在本次限定范围均为QA PASS；不代替C/S/T审查或③关闭。

源码6项基线 `64f01cde915982f32c7aa1b475c6905ea10800d6dc92953012c7960f225f2cec`（`qa-images-code-baseline.json`）。修前输入15项 `7e5271efb6049e9f35f7e8e90f96b7fe80189780fc21c8732d15bafd9b62c2ef`，`mini-images-input-baseline.json` / `mini-images-before/`。正式变更测试2文件基线 `78980fe7bbf934545da81605836f63c7f79961fcf981bca7bba35e9b1dd55d20`；测试输入5文件基线 `b45271253c3c675e02e81a9dad7e76d5b8594bd72501b2b1a075ffc68c514d2d`。均非只按Git HEAD标记。

需求：kit2026-11-06-3 F03-AC04/B7、F04-AC01/B1/B2/B3及F04-AC02；IF08/AD009官方saveFile移动与只删自建文件。原型/设计依据及实际读图范围见 `qa-images-visual.md`。此前字段/数据无影响集不重跑，9份新旧manifest末次核验通过且暂存索引exact，见 `qa-images-final-verification.json`。

环境：实际项目 `miniprogram`，wechatide0.3.11/Codex、automator0.13.0/9420、SDK3.18.0；`qa-images-status-summary.json` 显示版本equal、登录未过期、无需CLI token。当前源编译刷新与原生操作见冻结runtime及 `qa-images-grid-compiled-refresh.*`。工具refresh只作触发证据；后续真实入口操作和新读作为构建运行证据。

边界：选择器/相册、普通失败/授权拒绝/提示取消为受控外部边界；真实入口tap/input、页面绑定/生命周期、实际解码/canvas/PNG/JPEG、官方fs.saveFile移动、同路径读取与清理均真实运行。没有真实系统相册写入、外发请求、真机或独立外部服务调用。原库fresh快照0600；冷重建只在合成analytics=false状态，原analytics=true通过受控reportEvent和readOnly reload恢复后逐key新读exact，未冷启原数据。

## AC回链与改动覆盖

| AC-ID/P-ID、BUG与原TC | QA TC / 改动 | 要求方法与实际执行/断言时点 | 原始证据 | 结果及限制 |
|---|---|---|---|---|
| F04-AC01/B1/B2，kit-001，TC035 | TI01；collage.js→kit-img.js→work-files.js传格号/唯一名 | 真实目录→九格503×307，四批实际相册path每批grid1–9、36唯一；实际36张PNG逐像素对正确源crop，列168/168/167、行103/102/102；正式集成两批同预期 | `qa-images-grid-result.json`、`qa-images-grid-{success,fail1,fail3,allfail}-captures.json`和同名PNG；目标TAP | PASS；系统相册最终命名另列NOT-RUN |
| IF08/AD009，kit-001影响，TC037/038 | TI02；新旧命名清理/官方移动/在途引用 | 每批结束目录新读为空且源保留；第1保存hold时自建path可读，真实返回卸载后才放行callback，再新读为空且未继续；合成false冷重建清新/旧名、保foreign | `qa-images-grid-*-cleanup.json`、`qa-images-grid-held-readable.json`、`qa-images-grid-unloaded-release.json`、`qa-images-cold-cleanup-result.json`；TI02正式测试 | PASS；官方move限此SDK3.18.0，首轮冷探针方法失败已保留 |
| F04-AC02/B3，kit-001影响，TC036 | TI03；逐张异常/权限停止影响 | 四批9/0、首格fail后8/1、第三格fail后8/1、0/9；首格权限拒绝后1failed/8unattempted、提示取消，实际仅1次相册边界调用 | `qa-images-grid-result.json`、`qa-images-grid-denied.json`、`qa-images-grid-denied-boundary.json`、captures | PASS；真实系统权限弹窗NOT-RUN |
| F03-AC04/B7，kit-002，TC039 | TI04；img.js/wxml/i18n平铺入口及绘制 | 目录→加水印→合成选图→真实输入TR19→tile tap；预览与保存实际绘制参数一致，9行/-30°/交替半步错位；实际800×600 JPEG在相册边界读取 | `qa-images-watermark-tile-trace.json`、tile预览PNG及实际JPEG、`qa-images-watermark-tile-captures.json`；正式TI04 | PASS；真实图像与实际读图联合证明，非仅查标签/trace |
| F03-AC04、IF08/AD009，kit-002影响，TC038/039 | TI05；共享保存、失败编辑、回单点/alpha | 一次成功后再注入普通失败，同页保图/文字/位置→改“用途 TR19”→重存成功且产物hash变化；tr单处无旋转保35%/5%；重选透明PNG→tile→真实JPEG白底 | `qa-images-watermark-after-fail.json`、failed/retry/single/alpha-captures及JPEG、`qa-images-watermark-result.json`、`qa-images-checkpoint2-release.json` | PASS；原生脚本末尾白底单点断言退出1，按同产物分析修正，详见migration |
| mp-kit-collage/img，kit-001/002 | TI06；新增44px tile/预览编号/汇总 | QA实际view_image读取同态原型、实现截图和实际产物；控件可见/选中/无溢出，新增tile与错位按源AC，原型不完整记录 | `qa-images-visual.md`及列出的实际已读图像 | PASS，限本次局部视觉，无整页像素一致声明 |

## 组合/补测闭合表

| AC/AD/TC与原要求 | 对象/初态、动作分支 | 观察时点/同对象新读 | 最低方法及有效证据 | 结果/剩余缺口 |
|---|---|---|---|---|
| F04/TC035；派发第1项 | 同503×307源；连续四批success/fail1/fail3/allfail | 每批saving结束后读取结果、实际相册边界9张、目录和源；产物内容独立核 | 原生绑定+真实canvas/png/fs；grid-result与四批captures/cleanup | PASS；本次闭合 |
| IF08/AD009/TC037；派发第3项 | 第1save hold、在途文件 | hold时读文件；原生返回后确认卸载，再releasecallback；之后目录新读/无后续调用 | `grid-held-readable`、`grid-hold`、`grid-unloaded-release` | PASS；本次闭合 |
| F04-AC02/TC036；派发第3项 | 第一张权限拒绝 | 受控modal返回cancel后读取同页结果、边界1次与8未尝试 | `grid-denied`、`grid-denied-boundary`、`grid-denied-captures` | PASS；系统权限本体未验 |
| IF08/AD009/TC037；派发第1、3项 | 重放真实grid新名产物+旧名+无关文件；合成analytics=false | cold触发后目录新读：[新名无、旧名无、foreign有]；精确清夹具后恢复原库/新读 | `cold-cleanup-result`、checkpoint1-restoration；首方法日志保留 | PASS；有效run2，不把run1超时填绿 |
| F03-AC04/TC039；派发第2项 | 目录真实入口；TR19/35%/5%/tile | 预览后保存完成，读取实际JPEG与trace；失败完成后确认同页保留，再改字重存新读 | tile-trace/preview、tile/failed/retry-captures、after-fail | PASS；成功与失败恢复同对象闭合 |
| F03-AC04/TC038/039；派发第2、3项 | 从tile切tr，之后重选透明源切tile | tr点击后同页参数/单绘制，保存读单点JPEG；重选完成后保存读alphaJPEG，最终释放后新读目录/钩子 | single/alpha产物、watermark-result、checkpoint2-release | PASS；原单点白底判据失效已明确，未重复原生链 |

表中省略前缀的原件均为本目录 `qa-images-*.json`。本表是唯一组合闭合表；子文档引用此结果。

## 正式测试与方法有效性

新增4例：原b2文件追加1例、新images文件3例，旧断言不改。`qa-images-migration.md` 提供独立AC/契约预期、修前原件、副本运行与两项方法修正。最终目标命令：

```sh
node --test --test-name-pattern='TI0' miniprogram/tests/review-test15-images.test.js miniprogram/tests/review-b2-collage.test.js
node --test miniprogram/tests/kit.test.js miniprogram/tests/review-b1-compression.test.js miniprogram/tests/review-b2-collage.test.js miniprogram/tests/review-test15-images.test.js
```

修前最终目标 `qa-images-before-target-final.tap`：0 PASS/4 FAIL；当前最终目标 `qa-images-target-final.tap`：4 PASS/0 FAIL。TI04修前命中“实际只绘制1次”的业务反例。影响集合 `qa-images-impact.tap`：180/180 PASS（176既有+4新增），无skip/cancel/todo。影响集合执行后仅调整新TI04两个断言的顺序以优先暴露绘制缺失，未改预期，随后只重跑4目标红绿；其余176未重跑。不得把最终180重跑作为本记录结论。

原生网格脚本退出0；冷清理run1探针超时退出1、run2退出0；水印原生脚本退出1（最后alpha单像素判据），此前所有分支已运行。保留原红日志/原产物后，`qa-images-artifact-check.cjs` 对同一JPEG的源透明内部38568像素验证：最小223、中位255、98.203%大于240，全部不透明，结合实读无黑底。该离线脚本退出0；有效水印结果是已有原生证据+同产物检查PASS，绝不改称原生脚本退出0。

本次不跑全量工程或变异门禁；遵派发交root在架构收口后安排。测试自身改动留待独立测试有效性审查，不自签审查通过。

## 平台风险与未验证范围

| 风险/检查 | 本次实际覆盖 | 未验证结果及解除条件/责任 |
|---|---|---|
| KIT-P02/TC005/TC040 | 原生页面绑定、受控相册普通失败/权限拒绝/取消、预览保持和停止条件 | NOT-RUN：真实系统选图、相册授权/设置返回、相册落地与最终系统文件名；需独立验收在授权真机执行 |
| KIT-P03 | 此次503×307切格、800×600水印、300×200alpha真实canvas及产物 | NOT-RUN：真机大图内存/时序、4096边界；需真机平台风险验证，不外推本次小图 |
| KIT-P06 | 限kit两BUG与实际影响，AD009限SDK3.18.0官方move | NOT-RUN：L3全量和其他工具族/设备/SDK；保持原风险台账，由主理人/独立验收安排 |
| KIT-P08 | 仅受控本机合成媒体，无真实系统相册写入 | NOT-RUN：后台隐私指引声明与真机隐私交互，需真实后台配置/设备证据 |
| 后端/数据库schema迁移 | 本次diff仅小程序图片入口/本地工作文件/i18n；不含后端或schema | N/A，QA按实际diff评估；本地文件命名与冷清理已单列TI02验证，未误归N/A |

上述NOT-RUN为原生系统/真机平台边界，未推迟当前派发必需的受控开发AC。现存权威原型缺tile/错行按源AC与root确认处理，详见视觉记录；本次未改原型或独立③台账。

## 缺陷/方法台账与计数

| BUG-ID或方法项 | 原现象/归属、责任 | 关联AC/AD与修复基线 | 本次结果/证据 | 当前状态 |
|---|---|---|---|---|
| kit-001（③原ID） | 每批产品文件名无本批1–9；mini源码责任 | F04-AC01、IF08/AD009；本记录源码6基线 | 四批36真实path每批1–9/尺寸像素相符，TI01红→绿及TI02影响PASS | ② QA回归PASS；③未关闭 |
| kit-002（③原ID） | 平铺无可操作入口/实际绘制缺失；mini源码责任 | F03-AC04/B7；同基线 | 真实入口和实际tile产物/单点/改参重试PASS，TI04红→绿 | ② QA回归PASS；③未关闭 |
| QM-IMG-01 | cold后不存在文件的accessSync探针超时；QA方法责任 | TI02；生产未改 | 原日志保留，readdirSync新读run2 PASS | 方法已修正，待独立审查 |
| QM-IMG-02 | 水印覆盖固定像素使纯白阈值误判；QA方法责任 | TI05；生产未改 | 原生退出1保留，同JPEG区域分析+实读有效PASS | 方法已修正，待独立审查 |

结果计数口径：本次TI01–TI06共6验证组PASS/0 FAIL/0 BLOCKED；4平台风险NOT-RUN、1后端/schema适用项N/A（N/A不计通过）；正式测试计数单独为180影响PASS和最终4目标PASS，不能相加成184不同用例。修复attempt `TEST15-IMAGES-FIX-01` 属本轮development_attempt；修前红例与2方法失败均不计新的有效实现失败，由root最终结算。未发现本修复基线新的实现失败。

## 原始证据定位与冻结

- QA运行开始：2026-11-20 09:48:40.664 +08:00。checkpoint1最后恢复09:52:28.998；checkpoint2水印执行09:53:35.523至恢复09:53:59.108；09:57:49.863完成只读释放新读。时间来自runtime ISO UTC转换，正式Node命令仅有TAP耗时，未据mtime推定执行时段。
- checkpoint1：`qa-images-checkpoint1-runtime.jsonl`、`qa-images-checkpoint1-restoration.json`、`qa-images-checkpoint1-restore-boundary.json`；保留cold首失败副本 `qa-images-cold-run1-*`。checkpoint2冻结日志包含此前事件，增量起点为09:53:35.523，不重复计作两次新执行。
- checkpoint2：`qa-images-checkpoint2-runtime.jsonl`、`qa-images-checkpoint2-restoration.json`、`qa-images-checkpoint2-restore-boundary.json`、`qa-images-checkpoint2-media-release.json`；最终新读 `qa-images-checkpoint2-release.json`。活动 `qa-images-runtime.jsonl` 不作为后续稳定冻结引用。
- 每批PNG和各JPEG的实际产品path、宽高、字节数与SHA256在captures；本地证据名不是产品名。脚本、原日志、生成截图、已读图范围、diff、基线及最终文件hash统一见 `qa-images-evidence-index.json`。
- 私密 `qa-images-private-original.json` 与原始 `qa-images-status.json` 为0600，不纳公开hash索引/摘录；只引用exact恢复布尔与脱敏状态。原始图像均本机合成数据。
- 最终manifest核验9/9通过：本images源码/测试/测试输入，以及既有fields/data相关基线；`indexExact=true`，diffCheck=0。无需重跑无影响前段，历史结论按原范围保留。本次生产源码/前段测试/索引未由QA改动。

## 切片交接与资源释放

必需材料已齐：本记录、migration、visual、正式测试与原始红绿/影响结果、原生文件/恢复/图像证据及索引。无本次必需AC缺口、无待补附件；下一步由root架构收口、安排C/S/T及最终工程检查。

结束现场经新读核实：`pages/overview/index` 单页栈；K6及额外1项原值exact；maintenance=null、reloadPending=false；QA通用hook与媒体hook均undefined，恢复boundary pending=0，无未决相册回调。应用工作目录为空，本次3个QA合成源已移除；源图在保存与卸载断言时保持，最终仅清授权QA源。平台临时文件与借用源未强删。

GUI/CLI/SDK操作权现交回root：控制器已在finally断开且退出0（checkpoint2-release）；无在途保存/未处理提示/已知未知副作用。保留微信开发者工具项目及9420服务，不关闭他人后续使用的栈。本席停止原生操作及进一步代码写入，结束交接；③BUG与平台项保持原独立状态。
