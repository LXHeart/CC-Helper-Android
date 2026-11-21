# DEV-review-20261117-01 · round 1 · 正确性独立发现

审查员：挑得细。**结论：FAIL，9 项阻塞。** 其中 3 项涉及全量清空/恢复，1 项是总览错误卡进入模块后误报空态，2 项是待办撤销时机与返回位置，3 项涉及图片流程。以下是代码反例；所缺原生证据另列，不重复计为产品缺陷。

**输入与隔离。** T-review-001 v1.0（A1/A2/A3/B1/B2），architecture v2.1 §3–4、data-model v2.0、六模块当前 PRD/requirements；project/expiry/ledger/weight 为 2026-11-16-4，todo/kit 为 2026-11-06-3。IF-project-01…08 以 `docs/development/project/architecture.md:108` 的本地调用契约表为准。视觉依据沿派发的原型与 design-direction/design-tokens，本席没有操作 GUI 或独立目视截图。N=2 含主会话，未再委派；本席未见父会话、他审意见或历史审查。仅写本文件。

**基线与范围。** 下文 `E` 为 `docs/development/project/tests/DEV-review-20261117-01`。HEAD `9000bd6402f5e5ab037e79ccf58f4644b5e257bd` 不是全部输入；按 `E/review-production-diff.patch` 与工作区核实 35 个已跟踪改动及未跟踪 `miniprogram/utils/storage-runtime.js`。派发命令 `python3 /Users/LXH/.codex/skills/fused-mp-dev-team/scripts/baseline_manifest.py --root . --verify docs/development/project/tests/DEV-review-20261117-01/review-input-baseline.json` 在检查前后均返回 `ok:true, changed_files:[]`，525 项，聚合 `9fc2300292b0a463db56c0b012f495c8193564a075de732120ea471d736e07ab`。各 R-ID 均绑定此基线。

| 范围 | 实际对照的入口与依赖 |
|---|---|
| A1/A2 公共层 | `miniprogram/app.js`、`utils/{storage,storage-runtime,todo-store,ai,alerts,track}.js`、设置、todo 导出/列表与各模块会话钩子；原始读取分类、写准入、队列、五键日志、补偿、提交点与再次写入 |
| A1/A3 业务层 | expiry add/category/alert/detail/home、ledger detail/index/stats、weight add/index/list/stats、overview 与 `utils/{ledger,weight}.js`；分类唯一性、账目删除、撤销目标、体重成组回填/来源、坏输入和模块出口 |
| B1/B2 与共享配置 | `pages/kit/{img,collage}` 的 JS/WXML、collage.wxss、`utils/kit-img.js` 和 `utils/kit.js` 计划、i18n、根 project.config.json；产物实测与保存路径、解码晚回、排序/调宽/删除、批次锁、逐格保存和汇总；配置指向现有总览路由 |

**取证方式。** 下列步骤均可在项目根用 Node 22 与 `miniprogram/tests/_page-helpers.js:23` 的内存 wx 桩、`:77` 的生产 Page 构造器重复。不载入用户存储。App 场景捕获实际 `App` 定义后调用 `onLaunch`；计时/IO/Canvas 原生回调按各条说明受控。结果为本席运行所得，不以 QA 报告或测试总数代替。未跑全套。

### 全量清空与恢复

**R-C-001 🔴 回滚后最后一次读库失败，仍返回“完整失败、可以继续”的终态。** 位置：`miniprogram/utils/storage.js:678`、`:687`、`:709`。依据：IF-project-03 v2（`architecture.md:114`），§3.4 第 4/5 步，`data-model.md:97`。在已确认可写的库与 prefs 上触发全清；使 prefs 删除失败、五键补偿和逐项核验成功；从清理日志成功起，仅使随后主键读取失败，枚举确认主键仍存在。实测 `status=failed, recoveryRequired=false`、维护状态 `ready/blocked=false`；同时读状态 `ioError/writable=false`，紧接着一笔合法 `commit` 返回 false。旧值没有被本次探针删失；不一致的是向调用者承诺的终态及后续写能力。建议公共存储负责人将“原键补偿已确认”和“重新取得业务可用状态”分开判断；后者未知时提供可明确重试读取的状态，复核下一笔无关写与新读。若要区分“已恢复但另有读错误”，由架构同步明确 IF，而不继续返回现行 `failed` 含义。

**R-C-002 🔴 成功全清后，设置页会把原密钥输入草稿重新填回。** 位置：`miniprogram/utils/storage.js:639`、`miniprogram/pages/settings/index.js:198`、`:375`、`:543`、`index.wxml:150`。依据：expiry F-05-AC-11/12（`docs/requirements/expiry/requirements/F-05-设置.md:76`）、IF-project-07、全清完成文案。把设置实例放在页面栈，用 `onAiKeyInput` 输入未保存的合成草稿，执行真实 `clearAll` 后按设置页面路径调用 `showClearResult`。实测 `status=cleared`、完成提示存在，但 `aiKeyDraft` 与绑定密码框的 `aiKeyInputValue` 都仍有原输入。问题在当前会话，已保存的物理密钥并未被证明残留。建议在全量成功提交时失效设置实例自己的草稿和绑定值；取消、失败、仅清 todo 应保留，多个在栈设置实例亦应按作用域处理。责任：设置页/会话失效负责人。

**R-C-003 🔴 全清后的体重新增表单沿用旧草稿日期，并能把新记录保存到旧日。** 位置：`miniprogram/pages/weight/add.js:399`、`:504`、`:606`，全清分派 `miniprogram/utils/storage.js:637`。依据：IF-project-07，weight F02-B7、F-02-AC-01/22、F-07-AC-16，expiry F-05-AC-12。真实新增页先选 `2025-01-01` 并输入 65；保持该实例在栈，成功 `clearAll` 后调用原页 `onShow`。实测数值清空，但日期仍为 `2025-01-01`；只输入新的 66 并保存，新读主键该条仍为 `2025-01-01`。`invalidateSessionState` 重置了 `dateTouched`，却复制保留旧 `form.date`。正常入口可由体重辅助语音页进入共享设置（`pages/weight/voice.js:375`）。建议体重负责人按模式重建干净的日期/单位/编辑引用，覆盖原实例返回后二次保存；只清 todo 或全清失败不得影响该日期。本席验证了新增日期，未把其他编辑字段计成独立缺陷。

### 总览与待办

**R-C-004 🔴 总览识别了坏集合，“查看”进入记账/体重首页却说没有记录。** 位置：`miniprogram/utils/storage.js:162`、`:184`、`miniprogram/pages/ledger/index.js:189`、`miniprogram/pages/weight/index.js:191`。依据：ledger F-01-AC-09 与其“无法取得有效账目集合”规则（`F-01-记账首页与账目列表.md:71`）；weight F-01-AC-14（`F-01-体重首页与快速记录.md:118`）；project 单卡失败与 IF-project-05。令 schema5 的 `ledgerEntries`、`weights` 为对象而非数组，其余字段合法，从生产 App 冷加载。结果：两种 `moduleErrors=invalidCollection`、禁写、两张总览卡正确报错；用同一 DB 执行两个真实模块首页的 `render`，均为 `empty=true, loadError=false`。用户从错误卡进入后看不到所需重试；只读占位数组并非业务空。建议相应模块消费对应的 `moduleErrors` 并保留真实重读出口，连查统计/列表消费者，回归单模块损坏、另一模块健康、合法空及旧版兼容。

**R-C-005 🔴 完成写回之前已消耗撤销窗口；慢写成功时可能已无快速撤销机会。** 位置：`miniprogram/pages/todo/index.js:556`、`:560`、`:718`、`:734`。依据：todo `F-03-完成与撤销.md:50` 明定从**完成写入成功**起 `0≤elapsed<5000ms`，第 52 行及 AC-02/10/12；IF-project-06。给仅有未完成 A 的列表设置写回调屏障，调用真实 `onToggle`。实测写仍在途 1 次、盘上 `done=false`，页面已 `doneCount=1` 且显示撤销。先触发页面登记的 5000ms 到期回调，再放行本次成功写，重新读取 `done=true`，此时 `undoVisible=false`。已在途撤销失败后**重新给重试**是另一场景，不能覆盖首次完成的起算点。建议 todo 负责人用提交成功时刻控制撤销条和可操作截止；即时点击反馈可显示进行中。用成功后第 4999/5000ms、慢写、连续完成及失败重试回归。

**R-C-006 🔴 在“已完成”页快速撤销后，恢复的条目看不见。** 位置：`miniprogram/pages/todo/index.js:588`、`:599`、`:695`，`index.wxml:138`。依据：todo `F-03-完成与撤销.md:28` 要求必要时切换 tab 并定位恢复条目；F-03-AC-02/10。完成一条今日待办 A，成功回写后在窗口内切到“已完成”，该页仍可点底部撤销。实测撤销前 `tab=done, sections=1`，撤销成功后新读 `done=false`，页面仍 `tab=done, sections=0`；没有定位调用。持久化正确，失败的是操作后的可见结果。建议 todo 负责人在真实撤销成功时按当前本地日归段、切换并定位目标；验证跨午夜与列表其它行/旧撤销不受影响。

### 图片处理

**R-C-007 🔴 首图解码期间重选又取消，压缩和切图都丢掉仍有效的首图解码结果。** 位置：`miniprogram/pages/kit/img.js:109`、`:129`、`:140`，`miniprogram/pages/kit/collage.js:55`、`:73`、`:82`；重选按钮分别为 `img.wxml:24`、`collage.wxml:43`。依据：kit F-02 选图取消与解码状态（`F-02-图片处理内核.md:29`、`:67`）、F03-B8、IF-project-08。用 wx 选图成功/真实 `kitimg.decode`，只延迟 Canvas Image.onload；第一次选 120×120 后点“重新选择”，第二次选择器返回取消，再释放第一次 onload。实测两页均 `hasImg=true` 且没有可用解码对象；压缩 `imageReady=false`，切图 `decoding=true, ready=false` 持续不退。它既不是初始可选图空态，也不是可用的旧预览，必须额外重选才能继续。建议图片页负责人区分选择器请求编号与已接受素材的编号，或在解码期间禁止重选；验证取消、真正换图、迟到和卸载。

**R-C-008 🔴 长图默认宽度绑在已删除的第一张，剩下一张仍被错误缩小。** 位置：`miniprogram/pages/kit/collage.js:67`、`:166`、`:175`。依据：kit F04-B5 默认取第一张宽、单张拼接等价于原图（`F-04-拼图工具集.md:48`、`:57`）、IF-project-08；两个反例尺寸都小于 640 导出上限。用真实选图与计划入口添加 A=100×100、B=500×100，不编辑宽度，删 A。实测有序源只剩 B=500×100，`plan` 和实际用于导出的画布尺寸却是 **100×20**。首次选择时直接把 A.w 写进 `stitchWidth`，未区分自选宽度。建议拼图负责人仅锁定用户明确输入的宽；默认随当前第一张更新。回归调整顺序/删除后重算、显式覆盖保持与 8000px 上限。

**R-C-009 🔴 连续切图导出不回收上一批自有临时文件。** 位置：`miniprogram/pages/kit/collage.js:224`、`:244`、`:265`、`:29`。依据：kit `F-02-图片处理内核.md:71` 明定“连续多次导出，临时文件不累积（每次导出前清理上一批）”；IF-project-08 本地临时产物链。真实页面和 kit-img，wx 导出回调每次给唯一临时路径，文件系统桩记录 unlink；在同一页连续导出两批九格并卸载，实测相册边界成功 18 次、删除 0 次，合成文件清单剩 18。此处证明代码没有要求回收；未测微信何时自行回收或真实设备配额。建议图片负责人追踪当前页生成的临时路径，待在途相册消费结束后清理，覆盖失败/中断与连续导出，不能删除用户选的源图或仍在使用的预览。

### 已核事实与尚缺的必需证据

- 本席静态核对了主库删除与分类查重移入 `commit`、todo 写入使用出队重读、日志准备读回与最终删除提交、压缩直接保存已测路径、网格批次单次汇总；没有以此宣称整个事务、相册或视觉验收通过。各 R-ID 所述为本次实际差异或其直接消费者，不凭现有工程六闸通过撤销反例。
- **A1/A2 原生确认与冷启动恢复：BLOCKED / NOT-RUN。** `E/qa-a1-record.md:35`、`:76`，`E/qa-a2-record.md:43`、`:85`、`:94` 区分了模拟器实际点击、系统确认回调替身及实际进程重启。按 T-review-001 第 38/40/41/48/62 行，需在授权的隔离模拟器环境完成账目删除及全清/todo 清空的确认、取消、返回原实例，并对实际存储键演练一次中断后冷启动恢复、核五键和日志；已有 Node 故障补偿矩阵有价值，不能单独证明上述原生动作。
- **A3 错误卡/焦点/输入：部分未验证。** `E/qa-a3-record.md:41`、`E/qa-a3-02-record.md:62` 记录了错误卡原生 QA、精确删空、系统返回/手势、日期 picker、单位系统确认及焦点/同状态原型限制。已测三空格不是删空；新 R-C-003/004 还应从实际卡片或原实例进入/返回。由主理人协调可输入空值、处理系统控件的通道，QA 保存相同状态下的可观察结果；已有方法是否等价交 testing 判定。
- **B1/B2 证据边界。** `E/qa-b-02-record.md:18`、`:22`、`:27` 与 `E/qa-ux-record.md:9` 给出了模拟器实际 Canvas、成品和外部相册回调边界；本席没有把这些记录写成独立目视。真机授权/真实相册写入、物理大图内存/时序、真实读屏与整页视觉等同仍未验证，沿 T-review-001 第 62 行与架构 §4 分列。图片回归需同时核当前素材与导出文件、受控取消路径和临时文件生命周期。
- **工程门槛。** `E/qa-project-gates-02-record.md:7` 起记录六项退出 0；F/S/SB/N、13 锚点分别见派发的迁移记录及 `E/qa-anchors-record.md:3`。本席未复跑六闸、全量变异、第三方独立验收或平台操作，也不对其他专业席的方法作裁定。

以上 9 项交主理人转评审官裁定。修复后由对应小程序负责人提交修复基线，QA 回归上述原路，本席再按修改单定向复核。
