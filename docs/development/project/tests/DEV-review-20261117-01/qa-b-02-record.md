# DEV-review-20261117-01 / QA B-02回归记录

执行QA「测得全」`/root/qa_review_intake`；2026-11-17 Asia/Shanghai；fix_attempt_id **B-02**，关联BUG-review-016、CR014/015、TC012–015、IF-project-08 v1。**BUG016本轮独立QA回归PASS；所列必要影响通过，未发现新生产FAIL。** B-01有效失败1保持历史，不重置；正式关闭仍交原维度审查/裁决。本报告不代表全项目门禁、完整视觉或③独立验收通过。

## 基线与执行前提

- 输入35生产 `mini-b-02-source-baseline.json=0298b237c81c3736d2af906bba84706c9cf52a520a99e8c018ddb2a5edbb114c`；原436输入 `mini-b-02-output-baseline.json=4efae6b49d5e98932944ddffb0965db71d81c8538be6cc5ef772b6bf637fbc30`。进入核验均PASS；唯一生产增量kit-img.js删除可选源crop x/y/width/height、保留物理dest。IF08完整输出契约未变。
- QA只改正式review-b2-collage.test.js及qa-b-02-*；436输入对比只有该测试变化，生产35退出核验未变。输出436 `qa-b-02-output-baseline.json=bb5eaf8dc2f347ef873c05ebe6c39137735b49838f36302b2813e0ca40279777`。清单、输入diff/核验见input-files与baseline-checks；无提交/index变更/push/reset/stash、无后代，N=2。
- Node v22.22.3。先完整原166范围155/11红；11原crop期待归因后有据迁移并加2模型，168/168 PASS。原日志/稳定副本保留，详qa-b-02-migration.md。未执行全项目907/全量变异。
- 独立预期：architecture v2.1 §3.7/§3.9、F04 AC02–05/B2–B8、F02 AC04、既有qa-intake/BUG016的源crop像素预期。未根据生产函数生成expected。
- 当前CLI skill0.3.11/Codex/SDK3.18.0，项目实际miniprogram路径，逻辑375×721/DPR3；status明确传skill-version后versionRelation=equal、loginExpired=false。GUI由root移交。最初overview单页、无旧probe/loadError；测试修改先固定再进入原生。
- 真实元素query/tap/input操作，不用setData/callMethod替代业务入口。wx.chooseMedia只返回本席自有合成源；相册保存为记录/可控失败替身；Canvas/decode/canvasToTempFilePath/fs.stat/readFile真实。权限分支另外持有showModal和openSetting外部边界回调，不冒称系统modal实际确认。总15个真实导出和15次相册替身调用（普通9+权限3+压缩1+拼接1+8000高1）。

## AC / TC / 风险回链

| AC / IF / P | TC/方法/执行环境 | 实际结果与证据 | 状态 |
|---|---|---|---|
| BUG016；CR014/015；F04-B2/AC05；KIT-P03/P06 | TC015-N01原G301×181，真实按钮选图/3×3导出、逐文件readFile | grid-file-1..9每份合法完整JSON；九PNG各RGBA通道与独立源crop全相等，重组全相等；红角22px、数字/四角完整。grid-pixel-checks与grid-all-channel-checks | **PASS独立原生** |
| 同原缺陷区分力 | 同一pixel-regression.py重放历史与当前产物 | B-01九PNG 0/9相等 exit1；本轮9/9相等 exit0；pixel-original-red/current-green保留 | PASS原红→绿；历史文件不改 |
| F04 AC02/B3；CR015 | 普通第三保存失败；真实Canvas+外部相册 | grid-result-fixed：9导出/9save，8成功1失败；逐格原因/预览恢复与native-grid截图吻合 | PASS；真实相册落地未验 |
| F04 B2；KIT-P03/P06大图 | 同基线作者4000×3000九原文件，QA独立源crop重算/目视 | large-independent-review、large-all-channel-checks：9/9每通道差0，重组相等，物理1334/1333×1000大于显示260×195 | PASS采信后复核，**非QA重跑**；同helper同SDK无额外代码变化，本轮小图独立入口已证明运行基线，因此不重复大图操作 |
| F03压缩/B1 / IF08 / KIT-P01 | G301×181实际试压/保存；真实JPEG和stat/新读 | compress.jpg 4837B、301×181、4.8KB/tries1、源对照平均RGB绝对差0.620638；保存收到同测量path，导出总数仍13。compress-file/result/saved/checks | PASS独立原生；真相册仍替身 |
| F04 AC03/B4/B5 / CR012–014 | 真选ABC→C上移两次→删B→40px→宽1000→导出 | stitch-planned/result/file：C/A设计1000×1440，PNG640×922/32450B，8角、白gap、C/A字形完整；corner/letter check与目视通过 | PASS独立原生；最终模板操作绑定实际命中 |
| CR013 / F04间距 | 已选CA真实tap 0/10/20/40 | gap-N-state：total1400/1410/1420/1440，gap状态和plan一致；40导出真像素另证 | PASS四种真实接线+40成品 |
| F04 AC04/B6 / KIT-P03/P06 | 真选1000×8000、点导出；再删换1000×8001、点禁用按钮 | 8000文件640×5120/75857B、四角完整，缩放源平均差0.0077899；8001 overflow=true、提示/disabled=true，tap后exports/saves仍15 | PASS独立原生；height-checks、meta/chunks、native-height8000/8001 |
| F04 AC04/B7/单图异常 | 真选择20份G、读上限按钮并tap；8000单图 | limit-state/after imgs20且ready、button“已达20张上限”disabled=true，tap不加；单图可导出且“只选了1张”提示 | PASS原生；20份为同一合成path、稳定id独立，异图20路径由Node上限逻辑覆盖 |
| F02 AC04 / IF08 / KIT-P02/P08 | 真导出按钮→第3相册边界注入auth deny | permission-result：2saved/1failed/6unattempted，仅新增3次export/save；一次guide，settings=0；受控确认回调后settings=1，真实页面汇总/逐格原因/滚动截图 | PASS页面到外部权限边界；**系统实际授权/设置点击仍NOT-RUN** |
| IF08其他分支/共享影响 | 正式Node30+B1 22+kit116 | 168/168，保留迟到/锁/全成全败/导出失败/权限确认/几何/QR恢复；新增2坐标模型旧crop逆改2/2红 | PASS Node；不替代以上原生证据 |
| 最终UI/令牌/原型 | 同G/同CA最终模板截图与对应原型、size读44×44 | qa-b-02-visual.md；已看稳定top/bottom、grid/权限/高度、原型同源截图 | PASS所列可见状态；既有结构差异和完整视觉限制保留 |

## 实际diff覆盖与迁移

生产唯一diff为kit-img.js源区域参数删除，不改调用页面/几何/尺寸/格式/状态。覆盖优先：BUG016真实整数crop反例→physical小于/大于显示的大小图→共享B1 JPEG同路径→stitch缩放长图→8000高实际文件。QR保持真实方法Node影响冒烟，resize/watermark沿B1 Node；photo/beads未改业务，不无依据扩其全流程，也不声称原生已验。

本席测试变更有独立依据：官方可选源区域、IF08完整图、原22→55像素失败。本次11处只迁移源/目标字段归属，全部原几何/调用次数/错误恢复/汇总/预览断言保留。fullSource为当前接口策略检查；新增模型是已观测SDK行为的有限外部边界，不用模型代原生。详migration.md，原红日志以及精确test-migration.patch可审。审C独立结论待后续派发。

## 缺陷状态 / 方法及工具问题

- BUG-review-016：B-01 FAIL历史保留；B-02原反例与上述影响PASS，建议关闭待审C/裁决。无新增生产BUG、无B-02有效回归失败，累计失败仍B-01的1次由root结算。
- 首次两个native-read查询脚本漏闭括号返回语法错误，未改业务。首查询失败后仍执行button outerWxml成功且disabled=false，再点导出；第二次同脚本查询仍失败。已保留grid-ready/result失败输出，修正脚本后grid-result-fixed完整数据确认9次结果，再逐文件新读。属QA方法错误，不计生产FAIL；此后批脚本run每步解析JSON/非0立即停止。
- 请求过不存在的automation_native_action帮助，CLI明确unknown tool；随后只使用实际帮助列出的工具，没有拿小游戏tap代小程序操作。真实系统modal未通过可用原生工具验证，采用明确外部callback边界完成客户端逻辑，系统交互NOT-RUN。
- 高度8000单文件75,857B的base64响应仍被截断，exit0却JSON不完整；fail-fast立即停，未继续换图。读取meta后分5段24000字符重读同path，重组长度/PNG像素核验通过。原截断height8000-file.stdout保留，不作为可解析证据。
- 初次RGBA getbbox比较存在alpha掩盖风险，已补每通道extrema复算和可重放像素脚本。此项是验证方法修正，未改变源图/expected；最终证据逐通道为0。
- 第一次stitch顶端截图处滚动过渡，另一次滚动后先读状态再截图得到完整顶角；最终对照用top-stable。所有先前截图保留，不将过渡帧判业务裁切。
- 本段web额外直读官方页未有可用正文，直接读取作者已保存官方原文精确章节，并核官方引用来自developers.weixin.qq.com；没有用不可得网页填造官方语义。Pillow已有库弃用警告无断言失败。

## 明确未验证与自然出口

本轮必需独立BUG反例、共享B1/stitch成品与可执行高度/数量/间距/权限页面反馈已完成。真机大图内存/时序、真实系统相册写入与授权弹窗/设置页、全语言/读屏/全部平台和完整视觉等同仍NOT-RUN；这些不由模拟器或外部回调替身代替。Node全成/全败、异步竞态保留受控边界，未额外重复原生每个组合。无全项目工程门禁/变异/③验收/发布动作；下一步root安排审C/原维度审查与统一项目门禁。

## 恢复、版本与冻结

pre-restore确认各页exporting/saving/compressing/picking/decoding均无活动；restore逐引用恢复5个wx：chooseMedia、canvasToTempFilePath、saveImageToPhotosAlbum、showModal、openSetting。6个USER_DATA_PATH A/B/C/G/T0/T1精确删掉，probe删除；15个http://tmp输出列于restore.stdout由平台生命周期管理，不绕unlink；无真实相册/业务storage写。

released二次确认overview单页、probeNames空、六源全缺失、loadError=false。GUI已释放root，IDE保留；原型Chrome finally关闭，无本席在途CLI/Node进程。作者240证据退出也verify通过，证明采信原件未变；生产35未变。最终证据索引/manifest稳定后冻结停止写入。后续审查可由本报告、migration、visual、pixel-current-green与原pixel-original-red直接复核，不需猜附件是否齐全。
