# B-02 / BUG-review-016 作者修复回执

cycle-id `DEV-review-20261117-01`；T-review-001 / B2；fix_attempt_id **B-02**；关联 CR-014/015、BUG-review-016、TC-review-014/015、F04-B2/AC05、IF-project-08 v1、KIT-P03/P06。作者：小程序前端「跑得顺」，2026-11-17 Asia/Shanghai。B-01 已有一次有效回归失败，计数保留，本席不结算或重置。N=2，无再委派。

**本次最小生产修复与指定作者原生自查完成，交 QA / 原维度审查复核；BUG 尚未关闭，整体 IS_PASS=否。** 同一 G 反例、大小画布、4000×3000、B1 JPEG 同路径保存、1000→640 拼接的必需作者运行证据均已取得；正式 Node 现状为166项155过11红，旧源裁切断言的调整须由 QA / 测试有效性审查独立处理。本回执不能替代独立验收结论。

## 版本与权限范围

- 项目根 `/Users/LXH/claude/CC Helper`；实际运行工程 `miniprogram`；包根 `/Users/LXH/.codex/skills/fused-mp-dev-team`。
- 输入：主理人 B-02 有限修复派发、`qa-b2-bugs.md` / `qa-b2-record.md` / `qa-b2-visual.md`及原始 G 诊断；任务 `T-review-001.md`、architecture v2.1 §3.7/§3.9 IF08；需求/设计基准沿 `mini-b2-receipt.md` 所列版本，本轮无需求/架构/原型变化。
- 输入436文件：`mini-b-02-input-baseline.json`（复制 QA 的 `qa-b2-output-baseline.json`），聚合 `70098c53c72d06fce85fe5290f7df4c4b00beea662eb26afaa330f9ba49033d2`；原生产35文件聚合 `0f292d12505d27e9d33fdd26e01ea2354186b0fe631e8eab6c529e9ac4eee05b`。
- 输出生产35文件：`mini-b-02-source-baseline.json`，聚合 **`0298b237c81c3736d2af906bba84706c9cf52a520a99e8c018ddb2a5edbb114c`**。
- 输出完整436文件：`mini-b-02-output-baseline.json`，聚合 **`4efae6b49d5e98932944ddffb0965db71d81c8538be6cc5ef772b6bf637fbc30`**。
- HEAD 保持 `9000bd6402f5e5ab037e79ccf58f4644b5e257bd`；未提交，不能单以 HEAD 表示本次代码。35文件包含 A/B1/B2 既有生产变更及未跟踪 storage-runtime.js。
- 相对输入436只有 **`miniprogram/utils/kit-img.js`** 改变，56份正式测试文件全部原字节未变；`mini-b-02-final-static.json` 记录比对。未改后台/后端、契约、需求、QA原件、共享配置、依赖，未执行Git暂存/提交/push/reset/stash。
- 增量 `mini-b-02-incremental.patch` 对照 `mini-b-02-before/miniprogram/utils/kit-img.js`；该 before 的 hash 与输入436吻合。实现说明、诊断脚本和产物仅写 `mini-b-02-*` 作者证据。

清单由包内 `scripts/baseline_manifest.py` 生成并立即 `--verify` 通过，记录见 source/output-verify.json。cwd为项目根；命令 `python3 /Users/LXH/.codex/skills/fused-mp-dev-team/scripts/baseline_manifest.py --root '/Users/LXH/claude/CC Helper' --files docs/development/project/tests/DEV-review-20261117-01/mini-b-02-source-files.json`，完整输入用 source-tests-files.json，核验用 `--verify <对应manifest>`。口径为 `fused-file-baseline-v1`，显式逐文件 SHA256、排序 path:hash 用 LF 连接且无末尾 LF。

## 根因与最小修复

QA 原反例中 Canvas 原始首行红角22px正确，但成品红角55px，源/输出物理尺寸都101×61，页面显示260×156。错误发生在正确画布到文件的导出环节。旧 helper 将 `canvas.width/height` 同时传为源裁切 `width/height` 和目标 `destWidth/destHeight`，前者在该真实运行配置下切取了错误源区域。

本次只删除 helper 的 `x/y/width/height` 四个源裁切字段，采用默认完整源区域；保留 `canvas`、明确 `destWidth/Height=canvas.width/height`、格式、quality和回调。调用页面、几何、状态、源图片及目标尺寸不变。主理人已确认可在 IF08 既定完整图像输出语义下最小修正，无额外架构升级或自创接口。

官方资料于本次直接获取并保存：

| 官方资料 | 本次可确认的内容 / 文件定位 |
|---|---|
| `https://developers.weixin.qq.com/miniprogram/dev/api/canvas/wx.canvasToTempFilePath.html` | `mini-b-02-official-canvas.txt:5490` 起：源 x/y 默认0，width/height 可省略、默认为画布宽高减对应起点；destWidth/Height 描述输出尺寸。API页本身没有把 Canvas2D 的物理缓冲、显示坐标转换过程完全写明。 |
| `https://developers.weixin.qq.com/miniprogram/dev/framework/ability/canvas.html` | `mini-b-02-official-guide.txt:4745` 区分渲染宽高与逻辑宽高；`:4905` 起的2d生成图片例子传canvas而省略源裁切字段。 |
| `https://developers.weixin.qq.com/miniprogram/dev/component/canvas.html` | 已存 component.html/.txt；其中有1365×1365相关限制提示。本次4000×3000模拟器输出成功只对记录的SDK/环境成立，不推导所有机型/内存限制。 |

API原下载 `mini-b-02-official-canvas.html` 实际为gzip字节；解压版本为 official-canvas-decoded.html，另有可定位txt。**默认完整源区域和目标尺寸是文档依据；当前SDK下错误与修复效果是实测依据。** 不声称官方明确保证所有平台的源坐标换算，也不由模拟器测试宣告真机大图性能通过。

共享消费者影响：img（compress/resize/watermark）、collage、photo、beads、qrcode 均走 exportCanvas。指定范围内新增 B1 压缩和 collage 实物验证；B1 Node22与kit116通过。photo/beads/qrcode等未做新原生流程，不能从helper入参或 Node 推为真实像素已验；范围依主理人有限出口交 QA 判断，不自行扩业务。

## 指定运行证据

环境：官方 `/usr/local/bin/wechatide -c Codex` skill-call，skill0.3.11、基础库3.18.0、逻辑375×721 / DPR3；项目路径如上。选择器使用真实页面WXML与元素tap/input。选图返回本轮自有合成PNG；相册函数为记录调用与可控失败的替身。图片解码、绘制、canvasToTempFilePath及文件stat/read均为真实平台API。没有直接调用页面业务方法、setData伪造通过或真实相册写入。

| 核验 | 实际结果 | 原证据 |
|---|---|---|
| 原 G301×181、3×3，22px四角，格中心1–9/G | 9个PNG逐一原始RGBA等于独立源crop；重组301×181逐像素相等，首格红角22px。单格物理101/100×61/60小于显示260×156。9次真实导出/9次相册边界，第3次普通失败，最终8成功1失败。 | grid-result、grid-files日志；grid-1…9.png、grid-reassembled.png、grid-pixel-checks.json |
| L4000×3000、3×3 | 9个PNG逐一等于对应源crop，完整重组也相等；物理1334/1333×1000大于显示260×195；9导出/9次相册边界成功。 | large-ready/result；large-single-1…9.stdout；large-1…9.png、large-reassembled.png、large-pixel-checks.json |
| B1 compress G301×181 | JPEG301×181、真实4837B，页面实测4.8KB/目标200KB，q0.9/tries1。四角和文字完整，红角约22px；JPEG与源平均RGB绝对差0.6206（有损，不要求逐像素相同）。真实保存按钮收到被测同path，未产生第二次导出。 | compress-result（含base64/stat）及compress-save-state，compress.jpg、compress-checks.json |
| Stitch A/B/C选择→C上移两次→删B→gap40→输入1000 | 实际源C/A，设计1000×1440，导出640×922，显示260×375；8角标、C/A完整字形与白gap；C字mask IoU1，A0.9876（独立源图缩放对照，阈值0.98）；保存同path。 | stitch-*-run/stdout；stitch-planned/result-read/file；stitch.png、stitch-checks.json、check-stitch.py |

运行中20次导出（9+9+1+1），20次相册替身边界调用。G第3次失败后继续并没有修改；本次真实链仍保留8/1汇总。所有新真实图片由平台文件base64读回并解码存盘，不是屏幕截图的裁剪。作者已实际打开 G首格/重组、大图重组、JPEG、stitch图片；同原QA G数据检查数字与角标。未改UI模板/样式，本轮不另宣称全页面视觉或原型全覆盖PASS。

上述源码参数在真实API包装记录中已出现（源crop字段缺省，dest明确），文件结果与新逻辑一致，证明这份实现已经在记录的IDE/SDK运行。未取得独立全工程编译日志，不将导航回执称为完整编译门禁通过。

## 正式测试红项与独立迁移建议

命令：`node --test miniprogram/tests/review-b2-collage.test.js miniprogram/tests/review-b1-compression.test.js miniprogram/tests/kit.test.js`；日志 `mini-b-02-node-run1.log/json`，**166总计 / 155 PASS / 11 FAIL / exit1**。B1的22项、kit116项全部通过，B2为17过11红。仅一次正式执行，没有删测/跳测/改期望凑绿。

11项均在 `miniprogram/tests/review-b2-collage.test.js` 的旧源裁切字段期待处失败；当前返回undefined符合删除字段的实现，但这仍是当前正式测试失败，须独立复核后迁移：

| 现有项 / 位置 | 数量 | 原红断言与建议供QA复核 |
|---|---:|---|
| TC013 gap0/10/20/40，48–50行 | 4 | 把导出源height当成输出高；迁移为destHeight与绘图/plan保持一致，并验证源crop缺省，保留原gap和画布几何断言。 |
| TC014-01，52–55行 | 1 | 期待x/y/width/height/dest六元组；迁移为前四项缺省、dest640×154，保留所有坐标0.64倍率断言。 |
| TC015-01 failAt1/3，64–69行 | 2 | 九份源width/height数组旧期望；目标尺寸数组用于文件维度检查，源crop缺省。保留9次调用、唯一path、8/1与逐格状态、无自动重存等全部原断言。 |
| IF08 shared jpg/png/webp，99–101行 | 3 | 源crop六元组旧期望；验证省略源裁切、dest295×413、格式/quality/path不变。Node不能证明平台像素，须继续保留真实G/大图判据。 |
| IF08 qrcode，103–106行 | 1 | 源width/height=290旧期望；改验源crop缺省、dest290×290，保留保存path及预览恢复300×300。此项不等同新原生二维码业务验收。 |

建议不是作者批准后的测试改动。正式文件56份均与输入hash相同；QA / 原测试有效性审查员须独立核官方依据、实际像素反例与测试契约，保留本轮红日志。不能把11红简单过滤成155/155，也不能用参数断言替代输出像素断言。

最终 `node --check miniprogram/utils/kit-img.js` 与限定 `git diff --check` 均exit0；详见 final-static.json。无全量、变异或验收扩跑。

## 工具异常、恢复与交接

- 大图最初三次只读取文件请求使用已弃用 `--args` 被CLI拒绝；更正为已发现的 `--args-file`。随后三份组合读取stdout超过约64KB被截断，虽然exit0却不是合法JSON，已保留原件；分别单文件读回成功才用于断言。不是三次产品导出重试或额外回归失败。
- stitch首次只读结果查询错误访问不存在的`p._canvas.width`，返回MCP_TOOL_ERROR；没有改变状态，也未重复导出。随后从实际export记录读取成功。原失败日志保留。
- 本地stitch检查最初系统Python缺PIL，改用宿主bundled Python后生成结果；不新增依赖。Pillow getdata弃用警告不影响本次执行。上述工具/读取问题不计产品FAIL。
- `pre-restore`确认所有页exporting/saving/compressing/picking/decoding均无活动。`restore`逐项核3个wx原函数恢复true，精确删除5个自有USER_DATA_PATH A/B/C/G/L，移除__miniB02，并navigateBack delta3。
- `restored-state`二次核overview单页、probeNames=[]、5源均缺失、loadError=false。20个http://tmp导出文件留平台生命周期管理，未尝试unlink；仓库内合成输入/导出物保留证据。业务storage和真实相册均未写。
- 最终登录状态采样 **2026-11-17 12:39:51 +08:00**，loginExpired=false，skillVersion0.3.11，身份已脱敏；该次状态查询未传agent技能版本，versionRelation=skip_check，不能冒称该查询进行了版本一致性比对。
- GUI已明确释放给主理人；无在途CLI、测试、截图或导出任务，IDE保留供QA；没有close/quit、后台监控承诺或新代理。证据清单 `mini-b-02-evidence-baseline.json` 冻结本席本次稳定文件，报告只索引它不形成互相哈希。

交 QA / 原维度审查员：消费同G九文件/大图/B1/stitch证据，独立复现必要子集并处理11个正式旧断言；再由评审官结算 BUG016 与相关CR。真机大图内存、系统真实授权/相册、未列出的共享消费者原生流程仍NOT-VERIFIED；本轮不扩大范围，也不将这些限制改写成失败或已通过。无新增契约疑问，无新增平台授权/网络调用或持久数据迁移。
