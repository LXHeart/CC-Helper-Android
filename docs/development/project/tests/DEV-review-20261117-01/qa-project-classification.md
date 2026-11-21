# 工程门禁首轮逐项分类与最小修复路由

2026-11-17；QA 测得全；`PROJECT-GATES-01`。以下分类解释初红，**所有原失败仍为 FAIL，未将诊断或静态反证冒充原用例重跑 PASS**。生产/工具/正式测试未改。主理人安排下一段有限迁移，本文不展开全量修复或变异。

## 共同证据

- 原始 minicheck：`qa-project-minicheck-run1.stdout`，188 检查，157 PASS / 31 FAIL，exit1。表中序号按首轮输出顺序；`qa-project-failure-markers.json` 保存每条原名、日志行与夹具赋值位置。
- **F（前置缺失）**：IF-project-05、architecture §3.1/3.4 要求真实读取建立资格；`storage.js:53` 初始不可写，`track.js:73` / `alerts.js:116` 在资格缺失时拒绝。原夹具只 `core.setDB` / 同步假 ready，没有 `storage.load()`。独立 `qa-project-prerequisite-probe.cjs` 仅替换 wx IO，真实生产模块：读取前 state=initializing、events=0、terminal=0；实际 load 后 state=ok、50/50 登记事件、terminal=1、重复0。输出 `qa-project-prerequisite-probe.stdout`，exit0。此诊断定位共享阻塞，**不证明每条识别、回填、埋点载荷及页面时序全部通过**。
- **D（数字漂移）**：selfcheck DoD91/103 及其依赖。已读 `docnums.js:90/194/237/287` 的口径，独立 Python 文件枚举 + 原始 npm TAP 得253个工程文件、52个 `.test.js`、959项；完整名单在 `qa-project-independent-counts.json`。253包括 assets/tests、排除隐藏项和两类工具project配置，不是253个生产源码；未改文档数字。
- 源码依据采用 architecture v2.1 / IF01v2、03v2、05v1、07v1、08v1 与 UX 规范，不能仅因实现变了而翻转预期。

## 31项分类

| # / 原日志行 | 检查与原红 | 分类、证据与责任 | 最小可执行修复 / 保留断言 |
|---|---|---|---|
| 1 / 28 | quiet save 无调用 | 静态守卫；minicheck:753 regex不识别嵌套参数或第三参。真实 `app.js:72 save(res.db,true,{keepCorrupted:true})`、`alerts.js:122 save(core.getDB(),true)` 存在；fail warn/!quiet检查已过。 | QA 识别完整调用实参；保留 quiet 写失败有安全warn、无toast行为和反向删除告警负控。 |
| 2 / 39 | 禁用 `gap:` | 静态扫描作用域；minicheck:1007 拼所有源类型。collage.js:176 的 JS `{gap:...}` 是 IF08/CR013合法几何参数。 | QA 仅在 WXSS/style CSS声明范围禁止gap；加合法JS参数正控和实际CSS gap负控。 |
| 3 / 47 | `L.imageInvalid` 缺键 | 静态 namespace；collage.js:179 `L=this.data.L.collage`，i18n/index.js:406键存在。:1263仅查顶层ns+首段。 | QA 统一作用域绑定，保留真实不存在键负控；不能放宽为任意同名叶子存在。 |
| 4 / 53 | `{saved}` 没调用 | 静态数据流；collage.js:246/253 以counts对象传fmt，定义saved/failed/unattempted；既有B-02真实8/1、2/1/6输出保留。 | QA 追踪明确对象别名/属性，仍让漏saved/拼错失败；不得删除占位符检查。 |
| 5 / 56 | 内嵌 selfcheck 红 | D，依赖前序DoD91/103数字，不是新的业务失败。 | 核计数后现有sync_docnums入口更新登记项，再有效串行重跑；不以stderr里的故意损坏日志替代根因。 |
| 6 / 67 | 所有埋点载荷探针0 | F；guard2009 / core.setDB2024；未建立可写资格。 | QA 正向通过真实load，再保留用户字符串泄漏、布尔/null、字段枚举每条断言；同时保留未就绪0事件负控。 |
| 7 / 69 | analytics_toggle 例外0 | F；guard2199 / setDB2212。force只旁路analytics，不能旁路读取资格。 | QA 先建立合法读取，再显式关analytics测试例外；未就绪仍必须0。 |
| 8 / 70 | home ready后0 | F；guard2558 / 假ready与setDB2561。 | QA 真实read前后分界，保留渲染先于事件、恰好一次、重复onShow。 |
| 9 / 90 | 到期终局toast0 | F；guard4026 / setDB4031；alerts:116资格闸。独立probe终局0→1、二次0支持根因。 | QA 建真实外部库再load，保持实际页面toast、归档统计排除及重复进入断言；不能用probe代替页面闭环。 |
| 10 / 91 | demo排除无home_view | F；guard4078 / setDB4094。 | QA 修前置后保留真实件/示例件混合的item_count与三态计数断言。 |
| 11 / 106 | storage含aiKey | 静态过宽；:4905禁整文件字符串，实际storage:573为清空安全slot标签。IF03明确该键必须纳入撤销/清空，IF01禁止导出。独立probe实际load不保留假字段，污染DB后core.exportPayload仍不导出。 | QA 改验DB/导出/埋点边界与真实clear槽；保留含合成密钥负控、撤销日志不导出。不能仅豁免aiKey字符串；原check后续直接clearBody要求也须核调用链。 |
| 12 / 107 | OCR result0 | F；guard4947 / setDB4965。 | QA 真实load后重跑选图→压缩→识别→回填，保留1次和载荷约束。 |
| 13 / 111 | add_fail0 | F；guard5125 / setDB5131。 | QA 保留具体fail_field与校验失败无落盘。 |
| 14 / 112 | detail_view0 | F；guard5146 / setDB5153。 | QA 保留无效日期不含remaining_days。 |
| 15 / 117 | voice error0 | F；guard5269 / setDB5278。 | QA 保留每原因分类+正确浮层+恰好1次，确认进入失败分支。 |
| 16 / 118 | voice empty0 | F；guard5315 / setDB5323。 | QA 保留空文本empty区别error、1次事件。 |
| 17 / 119 | OCR empty0 | F；guard5345 / setDB5355。 | QA 保留OCR真实空文本分支、1次事件。 |
| 18 / 120 | no_key0 | F；guard5374 / setDB5377。 | QA 无密钥但主库合法读取，保留no_key及未启识别通道。 |
| 19 / 123 | unread home_view0 | F；guard5444 / setDB5447。 | QA 保留unread_count真实期望及分母。 |
| 20 / 126 | 结算一次0 | F；guard5496 / setDB5507。 | QA 保留抽取失败规则兜底、事件只1次、不伪报error。 |
| 21 / 127 | 主路径结算0 | F；guard5535 / setDB5551。 | QA 保留主路径优先和一次性回填，未重跑前不判功能通过。 |
| 22 / 128 | no_field兜底0 | F；guard5576 / setDB5587。 | QA 保留no_field区别not_extracted闭集和1次结算。 |
| 23 / 131 | ready.then数量32<35 | 硬编码扫描自检；独立scanner实际116文件/32链/32合规/0违规。A refactor将重试集中，不能以历史35作为业务规格。 | QA 明确扫描清单/等价reload链与故意漏catch负控，禁止简单把35降为32凑绿。 |
| 24 / 132 | app直接赋storage.load链缺失 | 静态形状；app.reloadData:60–81 的pending包实际load，catch发布ioError不可写，再赋ready。IF05允许统一reload。 | QA 验错误注入→ready兑现错误/页面错误态、并发合并与完成后新读；保持无吞错假空。 |
| 25 / 157 | weight示例事件0 | F；guard7546 / setDB7576、7600。 | QA 建真实read后保留先看示例、未配key不启通道、事件1次。 |
| 26 / 158 | weight结果事件0 | F；guard7612 / setDB7622/7650/7667/7685。 | QA 各原分支分别重跑；核对听到/理解、回填及事件1次，不把最小track探针当整条通过。 |
| 27 / 166 | ledger重试无直接load | 静态形状；ledger:312–323调用app.reloadData(readOnly:true)→app:64真实load，带catch。IF05要求重试新读而非调用位置。 | QA 通过页面入口故障→恢复→再故障，测每次完成后新读/零写，并发允许共享pending。 |
| 28 / 176 | 结果image无名称 | **生产，BUG-review-017**；UX-A04。 | mini修WXML语义，QA原静态反例及结果状态复核。 |
| 29 / 193 | 3处禁用无局部提示 | **混合**：collage:37/76为生产BUG018；overview:14有R文案/maintenanceText/loading，是扫描解析遗漏。 | mini只修collage局部提示；QA扩展明确绑定namespace，仍拒绝任意未知变量，无提示负控必须失败。详见bugs文件。 |
| 30 / 204 | settings未直接clearDrafts | 静态形状；settings:524 clearAll→storage.finishCleared:675 invalidate(all)→:629 todo.clearDrafts；IF07要求仅真实成功点失效。npm中review-a2-protocol/pages已含失败/取消/成功和迟到回调断言。 | QA 追真实提交点后的结果，不把clearDrafts搬回页面提前清；保留失败/取消零失效及成功跨页面失效。 |
| 31 / 206 | 文档规模旧值 | D；独立枚举+原TAP确认253/52/959，9处散文登记项；handoff基线另由selfcheck报。 | 下一段docnums --check→有限同步→独立数对照。当前文档及原红保留。 |

归类数量：18项前置（17埋点+1终局）、9项静态守卫、2项文档/依赖、2项生产UX检查；第29含混合子结果。分类不互相抵销，未将全项目门槛判绿。

## 13个失配变异锚点（仅离线预检）

`qa-project-precheck-run2.stdout`：661总数，648可用，13失配，0不唯一、0缺文件，exit1。以下是定位与迁移路径，**尚未修改或验证新的变异区分力**。

| ID | 当前失配原因 / 必须守住的行为 | 最小路由 |
|---|---|---|
| M171 | storage写失败warn已改安全消息；旧errMsg串不存在 | 迁移到实际warn位置，仍需证明删除warn被对应守卫杀死，且不要求泄漏异常正文。 |
| M174 | clear辅助键数组被CLEAR_SLOTS/撤销协议取代 | 锚定corrupted槽及实际清空路径，验证缺删副本反例，保留失败回滚。 |
| M176 | getStorage下沉storage-runtime.readRaw | 迁移到共享实际读入口，保持异步读取/不回归同步全库读。 |
| M178 / M185 / M186 | app旧return对象消失，启动集中reloadData | 按各自启动参数分流/按内容分流/详情路径分流意图迁移；验证恒定pages[0]，不能把三个变异合并为无效文本替换。 |
| M218 | 默认分类保留已在finishCleared | 锚定真实成功清空发布，必须杀死清空默认分类。 |
| M297 | onLaunch函数体不再有旧self绑定 | 锚定实际onLaunch，仍检测禁止wx.cloud.init。 |
| M338 | 动态期望959而README仍693 | 独立计数后先同步已登记文档数字；保持把数量变小能失败。 |
| M390 | 图片解码初始化链因B段重构变化 | 锚定实际首次选图decode路径，保留“初始化后不解码”真实反例。 |
| M644 | noteTouched意图保护新增，旧条件失配 | IF07/CR003新条件须同时守用户删空与非空保护；不可回退只看当前值。 |
| M657 | ledger改用完整读失败判据，旧corrupted表达式失配 | 保持ioError/corrupted/badVersion不会显示空态、重试真读。 |
| M658 | todo错误分支格式/实现已迁移 | 对实际mutate读失败拒写路径做变异；确认正向合法写、错误拒写均命中。 |

下一段可先分F夹具迁移、静态规则迁移/UX源修、计数同步、13锚迁移四个有限工作包；每包保留初红/原预期/新独立依据和负控后再合并门禁。不得直接全量mutation-check。既有selfcheck的prototype VM `querySelectorAll/remove`诊断异常在stderr完整保留，它们未被六命令判作额外失败；VM不是浏览器，因此不能从DoD/optimize PASS推断真实原型交互无异常。
