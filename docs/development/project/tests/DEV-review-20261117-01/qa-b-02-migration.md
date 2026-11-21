# B-02 测试预期迁移与有效性依据

执行 QA 测得全，2026-11-17；BUG-review-016，IF-project-08 v1，fix_attempt_id B-02。生产只读。既有B-01失败保留，不修改qa-b2-*或作者原红证据。

## 独立依据与原红

QA先在B-02源码、旧正式测试上实际执行166项，结果155 PASS / 11 FAIL / exit1，见qa-b-02-node-before.log/json；与作者记录吻合。查看11处栈和断言后，均为把平台可选源裁切width/height当输出尺寸，或强制x/y存在；几何、次数、保存路径、汇总等无新红例。

依据并非“实现删了字段所以测试也删”：IF08要求完整有序图像；F04-B2/B5要求不变形/不裁切；B-01原生证据已证明显式源宽=物理宽会导致22px角标变55px。官方API本轮保存正文mini-b-02-official-canvas.txt:5490起列x/y默认0、width/height可选默认canvas范围、destWidth/Height表示输出尺寸；official-guide.txt:4905起2d导出例子只传canvas。QA读取上述精确章节，并核完整作者240证据manifest。额外web工具直读未返回可用正文，结论取自已保存官方原文与独立原生实物；不声称官方完整解释了物理/显示坐标换算。

迁移选择：输出尺寸断言改为destWidth/Height，并检查本helper不额外指定源裁切区域；完整像素的最终判据由真实PNG承担。省略裁切是当前经官方可选字段与实物验证的接口策略；若将来采用有据的显式完整区域策略，应重新核定，不应把本测试当永久禁止一切显式crop的产品需求。

| 旧红检查 | 数量 | 迁移及保留 |
|---|---:|---|
| TC013 gap0/10/20/40读取源height | 4 | 改destHeight；保留top/total/canvas.height/draw坐标；新增fullSource缺省检查 |
| TC014-01源/目标六元组 | 1 | fullSource与目标640×154；保留每一x/y/w/h×0.64断言 |
| TC015-01 failAt1/3九尺寸 | 2 | 检查九个dest宽高和fullSource；保留9导出、9save、唯一path、8/1/逐格原因/一次汇总/预览恢复/不自动重存 |
| 三格式共享helper源/目标六元组 | 3 | fullSource与目标295×413；保留格式/quality/path |
| QR输出源/目标宽高 | 1 | fullSource与目标290×290；保留保存path和300×300预览恢复 |

正式测试仍30项（原28+新增2），B1/kit原件未改；总168项全部通过，qa-b-02-node-after.log/json。迁移前稳定副本qa-b-02-test-before.js.txt，精确diff qa-b-02-test-migration.patch，迁移后副本qa-b-02-test-frozen.js.txt。没有删除/skip/todo用例，没有改错误枚举/预期计数、没有将11红从分母移除。

## 补足原生裁切盲区

新增两项外部Canvas边界模型只编码当前已观测条件：physical101×61/display260×156，以及physical1334×1000/display260×195；省略源crop覆盖归一化四角(0,0),(1,0),(0,1),(1,1)。模型不声称模拟所有SDK或像素插值。qa-b-02-control-source.cjs仅在Node内存恢复旧helper源crop，2/2新例失败，exit1，证明能识别本缺陷；未修改生产。

更强的原生判据为qa-b-02-pixel-regression.py：以固定G源的独立整数crop比对九格，检查RGBA每个通道差值极值都为[0,0]，再检查重组。原B-01九文件仍0/9等同、exit1（qa-b-02-pixel-original-red.json）；本席B-02九文件9/9、exit0（pixel-current-green.json）。前置PNG与预期不变，不能通过调整模型或数字伪造绿灯。

测试方法自查：最初诊断脚本用了RGBA差图getbbox；因透明通道全0时可能掩盖颜色差，最终明确补了所有RGBA通道extrema校验，对小图/大图各9文件全部重算。该方法纠正不改变生产代码或图像期望，最终有效证据为grid/large-all-channel-checks.json和上述可重放像素脚本。大图源/实际文件是作者原件，QA只读逐像素重算，明确不算本席原生重跑。

本席仅确认迁移有上述独立依据；**未自称审C已认可**。审C需要评审新模型适用范围、fullSource检查的接口策略属性与真实像素证据；未来平台差异仍以真实文件为准。
