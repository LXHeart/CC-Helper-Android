# B2 拼图链作者交付回执

- cycle-id：DEV-review-20261117-01；任务 T-review-001 / B2；CR-012～015 / BUG-review-012～015 / TC-review-012～015；沿 B-01 的 B 组初次实现，无新增有效送验失败计数。作者：小程序前端「跑得顺」，2026-11-17 Asia/Shanghai。授权 D-220及主理人本段派发，N=2、未再委派。
- **作者交付 PARTIAL/BLOCKED，IS_PASS=否**：四项生产修复完成、20项有限作者Node与138项既有影响测试通过、真实stitch产物有据；grid真实导出、44px修正后布局仍因元素通道超时未验证。该边界交QA接续，不替QA/三审/评审官关闭BUG。
- 本段只写collage.js/wxml、kit-img.js、i18n/index.js及mini-b2作者证据，未改正式tests、工具断言、需求、共享配置或依赖；未提交/push/reset/stash，不回退其他人的修改。

## 输入、产出与复算

输入：`dispatch-mini-b2.md`、`T-review-001.md` v1.0，architecture v2.1 §3.7、§3.9 IF-project-08 v1；F-04 AC02/03/04/05、B3～B8及F-02 AC04。需求/原型沿kit 2026-11-06-3、prototype/index.html 2026-11-06-4修订1，mp-kit-collage/renderCollage，kit design-direction/design-tokens D-022暖纸/D-176补绘。B1已消费QA正式record/visual/evidence-index；其真实JPEG与22项结论仅属原B1基线，不冒用为新kit-img参数后的原生回归。独立HTTP契约不适用；本地IF08无疑问/私改。

- 输入435：`mini-b2-input-baseline.json`复制 `qa-b1-output-baseline.json`，aggregate `47a8f2b31872e2d39b2e1ea72b4405f8c1f3b90c9869c9cb6f8cf97b23b99436`；包baseline_manifest.py verify通过见mini-b2-input-verify.json。
- 输出全部生产变更35文件：显式 `mini-b2-source-files.json` → `mini-b2-source-baseline.json`，aggregate **`0f292d12505d27e9d33fdd26e01ea2354186b0fe631e8eab6c529e9ac4eee05b`**。包含A/B1既有工作与未跟踪storage-runtime.js，不只列本段四文件。
- 输出完整可执行输入435：`mini-b2-source-tests-files.json` → `mini-b2-output-baseline.json`，aggregate **`ae076b75efaf0aff0be60e7b43629d12f24139c725d0b42ba373778c186423fe`**。相对本段输入只有四个生产文件变化，正式测试全未变，mini-b2-final-static.json已记录。
- HEAD仍`9000bd6402f5e5ab037e79ccf58f4644b5e257bd`；未提交状态须加manifest。`mini-b2-before/`是四文件输入快照，`mini-b2-incremental.patch`只含本段增量。

生成命令（cwd项目根）：`python3 /Users/LXH/.codex/skills/fused-mp-dev-team/scripts/baseline_manifest.py --root '/Users/LXH/claude/CC Helper' --files docs/development/project/tests/DEV-review-20261117-01/mini-b2-source-files.json`，输出重定向至source-baseline.json；完整输入同理替换files路径。核验用同工具 `--verify <manifest>`。工具schema fused-file-baseline-v1，逐文件字节sha256，聚合为排序path:hash用LF连接且无末尾LF。

## 根因、改动、同因范围

| 文件/问题 | 实现 |
|---|---|
| collage.js / CR012 | 删除旧this.imgs第二有序数组，data.imgs的稳定id/path/尺寸作为唯一顺序；解码对象按id映射，迟到解码仅附着仍存在的id。UI、plan、draw、export使用同一列表。删除全部后重新取得实际canvas节点；换图/卸载防迟到结果。 |
| collage.js / CR013 | 调用stitchPlan传`gap`，0/10/20/40实际生效；统一宽默认首图宽度。 |
| collage.js / CR014 | 预览与导出共用物理画布绘制，x/y/w/h同倍率，宽度上限640；物理高用ceil容纳末端不足一像素，避免裁边。取消预览4000硬裁剪，设计总高>8000禁导出并提示；超限预览再缩小但不改变判据。 |
| collage.js / CR015 | 固定批次图片/格子快照与进行中锁，串行export/save；普通单格生成/保存失败记录原因继续，其余9格仍尝试，结束汇总一次。权限拒绝停止后续相册调用，失败当前格、剩余unattempted，一次设置引导。恢复原完整网格预览并留逐格结果。降采样原图的裁切源矩形按原图比例还原。 |
| collage.wxml | 真实缩略图、稳定key、继续添加及20张限制、单图提示、总高与溢出提示；切分/间距选中项修正item绑定；按钮禁用/导出进度/逐格结果。实测button原生默认宽184px导致操作区撑开，最后用WXML内联44px固定尺寸修正，未改共享WXSS。 |
| kit-img.js | exportCanvas明确`x=0/y=0/width=canvas.width/height=canvas.height/destWidth=canvas.width/destHeight=canvas.height`，免去DPR隐式倍增。经主理人明确接受为IF08必要共享修改。 |
| i18n/index.js | 添加读图失败/数量限制/总高/批次进度/成功失败未尝试汇总与每格原因，不在页面脚本写中文业务字面量。 |

公共exportCanvas消费者img(compress/resize/watermark)、collage、beads、qrcode、photo。B1独立22项含resize/watermark及kit116已在新共享参数下通过；未原生重跑这些消费者，原B1实物不能自动继承，QA需按新diff补影响验证。未改kit.js纯几何与用户尺寸选项，未扩其他工具业务。网络/图片持久历史/账号/权限体系未新增。

## 作者验证

| 范围 | 命令、结果、证据 |
|---|---|
| B2有限作者逻辑 | `node docs/development/project/tests/DEV-review-20261117-01/mini-b2-author-check.cjs`，20 PASS/exit0；mini-b2-author-run1.log/json。真实Page/kit-img模块，只替换wx IO及canvas边界；不证明真实像素或系统相册。 |
| 共享影响 | `node --test miniprogram/tests/review-b1-compression.test.js miniprogram/tests/kit.test.js`，138 PASS/0FAIL/0SKIP/exit0；mini-b2-impact-run1.log/json。等于22+116，不重复累加旧作者/QA结果。 |
| 最终静态 | collage.js、kit-img.js、i18n node --check及限定git diff --check，全部exit0；mini-b2-final-static.json。 |
| 原生stitch | 官方CLI实际按钮/输入、真实image decode/canvas/export/fs.stat/readFile，A/B/C及C/A两份PNG；独立Pillow读回字节和尺寸，作者view_image目视；mini-b2-artifact-checks.json及下表。 |
| 原生grid | 多次元素query/tap超时；一次有限reLaunch、新导航后outerWxml仍超时，ready=false、exports/saves0，没有grid真实产物；BLOCKED。 |

20项覆盖：C调前、删B后plan/draw/export一致；四gap；1000→640所有轴缩放；非方/小宽；8000满高及超限；迟到解码/删除/清空重选/20上限；grid第1/3失败继续9次、全成全败、生成第3失败、权限拒绝2成1败6未尝试、批锁/重复点击/卸载、降采样裁切四边。**作者日志第8项名称写“8001 blocked”，实际夹具是8000+gap10=8010**，它覆盖严格超限分支，但未单独测8001；保留原日志不改写计数，QA补精确边界。普通失败与权限分类为Node实测，不能冒称原生系统授权已验。

Node完成后仅WXML44px尺寸变更，JS、shared helper未再变；20/138结果仍适用于逻辑基线。最终WXML按钮宽度运行验证受阻，不能用此前184px截图证明新布局正确。root原907测试的16红已由QA-impact处理6测试并54/54通过，是本段输入前事实；本席未重跑全量/最终门禁，不继续称16红仍待归因。

## 真实产物与通道边界

环境：wechatide CLI skill0.3.11/versionRelation equal/loginExpired=false，client Codex，真实工程 `/Users/LXH/claude/CC Helper/miniprogram`，基础库3.18.0，375×721/DPR3，截图608×1316。版本/身份脱敏记录mini-b2-status；初始overview。运行时有ready、batchCurrent、explicit dest尺寸及真实输出，新代码已实际执行；没有独立编译成功日志，不把导航/刷新回执等同编译PASS。

本地生成A300×180、B300×120、C300×240 PNG，彩色四角及字母；只在USER_DATA_PATH写三已知自有文件。chooseMedia返回这些路径；saveImageToPhotosAlbum是记录path并成功/失败回调的边界替身，canvasToTempFilePath包装转调真实API。业务storage、真实相册、身份/密钥均未触碰。

| 操作/实际文件 | 新读实测 | 可证明/限制 |
|---|---|---|
| A/B/C，gap40、设计宽1000，导出 | `mini-b2-artifact-original.png`，37240 bytes，640×1204，SHA256 `4de0a09724c13409a6e15fcce05c6fd7cddef997e3fbb8dedbacb4d0b1acd75a` | 设计总高1880×0.64=1203.2，ceil1204；真实图片A/B/C与各角完整，有白间隔。末行存在不足一像素的白色余量，非裁剪。保存边界path=本输出path。 |
| 精确data-i上移C两次、删B，gap40、宽1000，再导出 | `mini-b2-artifact-ordered.png`，27939 bytes，640×922，SHA256 `31d495e7ecc26ca04c4d6722e226fe4eeca994bd6da1ca71e5c96bba7d1803e4` | 设计高800+40+600=1440，×0.64=921.6→922；实物C/A顺序、不同长宽比例、四角保留，Pillow采样白gap与C/A背景色吻合；保存边界同path。 |

保存证据：mini-b2-stitch-result与mini-b2-ordered-result stdout中的exports/saves（后者大响应被截断，不作完整JSON证据）；完整第二文件重新单独读取为mini-b2-ordered-file-only.stdout，原bytes解码落盘并实际打开。第一完整JSON也取回原bytes，非截图裁剪。因第二合并响应大于工具输出限额，原截断件保留、不修补成假JSON。saveImageToPhotosAlbum为替身，**不证明真实相册落地**。

第一组 `nth-child` 选择器tap回执success但顺序未变，未计调序PASS；改用实际outerWxml中的`.op-btn[data-i="2"][data-dir="up"]`后读到A/C/B，再1上移及2删除，真实第二成品为C/A才计作者通过。

后续44px模板修改触发IDE重载；grid导航回执success但fixture/元素动作有timeout，部分随后的动作在前提失败后仍运行，未产出文件。该批错误保留，不算业务执行；本席已停止这种批式依赖动作并查实际页/探针。运行时及截图可读、grid空态可见，不能据此归因生产错误或宣称全CLI不可用。查到probe存在、exports/saves0后安全恢复；一次reLaunch overview再navigate grid后`mini-b2-grid-final-control`仍`timeout waiting for automator response`，按主理人有限出口停止原生取证。没有长offscreen/巨载荷/CUA绕行，没有权限绕过。

## 视觉记录与剩余工作

另见mini-b2-visual.md：作者已实际读取两份成品、stitch旧布局截图、grid空态截图和原型C/A截图。结果顺序/角标及内容层级有据；最终44px按钮尺寸未实际读回，整体视觉IS_PASS=否。节点显示尺寸、导出真实尺寸分记，不用canvas参数代替成品。

QA接续：独立回归CR012～015，补grid原生每格成品/9次相册边界与失败汇总，精确8001边界/其他负例；最终44px模板运行布局；共享kit-img对B1/resize/watermark及其他相关消费者的实际产物影响。保留真实系统权限/相册、真机性能、大图内存未验。原维度审查员复核源码和测试有效性，评审官据完整证据关单。本席不扩门禁或新功能，不代写正式tests。

## 恢复、资源与停止

- `mini-b2-recovery-pre-edit`：第一轮3wx原引用恢复true、源文件删除，exports2/saves2（替身）。
- `mini-b2-restore-grid-timeout`：第二轮3wx原引用恢复true，exports0/saves0，三已知源文件删除；随后无新probe写入。
- 最终 `mini-b2-released`：overview/pageCount1、probeNames[]、sourceExists=[false,false,false]、loadError=false/reloadPending=false、storageTouched=false。GUI释放给主理人，IDE不关闭。
- 两个http://tmp产物留平台生命周期管理；已知unlink会被平台拒绝，本段未重试/绕过，不谎报物理删除。仓库内synthetic源与原生成品保留为证据，不是用户数据。
- 无在途mini-b2 CLI/Node测试/原型browser任务；headless原型browser finally关闭。停止本席生产与证据写入后冻结manifest交主理人。IS_PASS否的阻塞不会被作者Node绿态或旧B1 QA结论覆盖。
