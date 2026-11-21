# 开发交接 · DEV-review-20261117-01 / TEST15

更新时间：2026-11-20T11:56:32+08:00（Asia/Shanghai）。**本批状态：PARTIAL。首裁14项原BUG及工程新增问题闭环；expiry-004因AD020公共字段回归整体受阻，DATA-FIX02正在修正。** D-223授权修复③ TEST-review-20261119-01 的15个确认缺陷；N=2包含主理人，专家串行交接。当前活动与恢复以[WORKING-CONTEXT C-021](../../requirements/WORKING-CONTEXT.md)及[本次活动记录](../../requirements/history/conversations/2026-11-20-test15-fixes.md)为准。

本次已实现待办数据错误与导出保全、提醒事务失败回滚和同页备份恢复、账目/体重异常字段与表单行为、九格批次编号及平铺水印。15项限定功能QA和工程新增按钮尺寸声明问题的修2回归均PASS。正确性独立审查已支持当前修复；安全新增阻塞0、登记1项普通事件件数字段的跨维契约提示；[测试有效性](reviews/DEV-review-20261117-01/test15-round-1-testing.md)与[首裁](reviews/DEV-review-20261117-01/test15-verdict-round-1.md)已齐，AD020已由架构及原C确认需修，AD021为QA表述勘误。**③原15BUG仍open，原“不通过”不由②改写。** 本批完成后的默认下一站为③ fused-mp-test-team，由用户发起对原周期限定回归；未自动发起、发布或提审。

## 交付范围、版本与可核验差异

源需求project/expiry/ledger/weight `2026-11-16-4`，todo/kit `2026-11-06-3`；原型`2026-11-06-4 修订1`。输入映射为`docs/requirements/{project,expiry,ledger,weight,todo,kit}/prd.md`、对应`handoff.md`与`platform-risks.md`；视觉依据为各模块`prototypes/design-direction.md`、`design-tokens.md`及`prototype/index.html`，expiry沿project设计稿。[QA接入与源AC索引](tests/DEV-review-20261117-01/test15-20261120/qa-intake.md)逐条关联原BUG/TC和适用需求。架构当前为[architecture v2.3](architecture.md)、[data-model v2.1](data-model.md)、[TEST15契约v1.2](tasks/T-review-001-test15-contract.md)。未改源业务需求、数据库schema、持久键或依赖；仅小程序端、正式测试与既有工程工具受影响，管理端/服务端无本批改动。

工作区为`main` / HEAD `9000bd6402f5e5ab037e79ccf58f4644b5e257bd`加未提交内容，HEAD单独不能代表已测版本。下表是当前有效快照；过去阶段清单保留历史用途，不再代表当前全集。

| 当前产物 | 精确文件/差异 | 内容摘要SHA-256 |
|---|---|---|
| 同一送审输入1155项 | [manifest](tests/DEV-review-20261117-01/test15-20261120/test15-review-baseline.json) / [显式清单](tests/DEV-review-20261117-01/test15-20261120/test15-review-files.json) | `eb65b56a150d6447f6829852bab20a668c65f25898e6445fa5d0c35e99669808` |
| 小程序生产35文件 | [manifest](tests/DEV-review-20261117-01/test15-20261120/test15-review-production-baseline.json) / [本次前后diff](tests/DEV-review-20261117-01/test15-20261120/test15-review-production-initial-to-current.patch) | `b6c7aa7a147f76577b5704b3c7352c11c0fc1220eb482ad6ef47ccae006e79cd` |
| 正式测试10文件 | [manifest](tests/DEV-review-20261117-01/test15-20261120/test15-gates-tests-baseline.json) / [本次前后diff](tests/DEV-review-20261117-01/test15-20261120/test15-gates-tests-initial-to-current.patch) | `d52836ab5097e6c8b0663a518512e066c4210c038d19f6e246055d8509a76d4e` |
| 工具2文件 | [manifest](tests/DEV-review-20261117-01/test15-20261120/qa-gates-repair-tools-baseline.json) / [本次前后diff](tests/DEV-review-20261117-01/test15-20261120/test15-review-tools-initial-to-current.patch) | `ef3536a86c47a150344ec4a629a81189af4a9e0c9c1ac3e0303d17fc3f54d4ff` |
| 契约3文件 | [manifest](tests/DEV-review-20261117-01/test15-20261120/arch-close-doc-baseline.json) / [本次diff](tests/DEV-review-20261117-01/test15-20261120/arch-close-docs.patch) | `31667f86d5aa219ae99b6463ac05d394c2e64306ed961787ad69380a39c02b2b` |
| 工程稳定输入469项 | [manifest](tests/DEV-review-20261117-01/test15-20261120/qa-gates-repair-final-input-baseline.json) | `1601472312c27ee93ba7f910e9f13c6cf29426eca8700870b3c8ee630155f00c` |

1155项是事实完整性池，不表示每席逐行读完所有文件。核验命令在项目根运行：

```sh
python3 /Users/LXH/.codex/skills/fused-mp-dev-team/scripts/baseline_manifest.py   --root '/Users/LXH/claude/CC Helper'   --verify docs/development/project/tests/DEV-review-20261117-01/test15-20261120/test15-review-baseline.json
```

Git由root唯一协调。保留任务开始前全部改动及3项已暂存测试文档改名，cached diff SHA `ac21981b4ae32af921415e1f5607a58e0f8560c6265b597591f0130b8fe7ed08`与[initial-index.patch](tests/DEV-review-20261117-01/test15-20261120/initial-index.patch)一致。本次未stage、commit、push、reset、stash或clean。初始264项manifest、`before/`原字节和initial-worktree.patch均留存；需提交时由指定提交人按本批精确diff分块处理，不能全量暂存夹带原有工作。

## 15项缺陷回流与适用AC

下表沿原③BUG-ID，不建立第二套验收状态。详细对象/初态/动作/观察时点、源AC和原件由各QA记录的唯一闭合表承载。表内PASS目前指②QA，最终关闭还须下方独立审查裁定；③均未进行本次修后独立回归。

| 原E2E-BUG / 修复attempt | 源AC、变化及适用回归 | ②当前证据 / ③状态 |
|---|---|---|
| todo-001 / DATA-FIX-01 | project A29、todo F07；损坏整条不再静默当空数据，错误与恢复出口 | [DATA-A01/02](tests/DEV-review-20261117-01/test15-20261120/qa-data-record.md) PASS；③待回归 |
| todo-002 / DATA-FIX-01 | todo F07-AC03/05、expiry F07-AC04/12；两导出拒绝缺失条目，恢复后同页新读 | [DATA-A03](tests/DEV-review-20261117-01/test15-20261120/qa-data-record.md) PASS；③待回归 |
| todo-003 / DATA-FIX-01 | todo F01-AC20/a2、IF06；坏源普通写拒绝，合法源失败/第二写保全 | [DATA-A01/02/04](tests/DEV-review-20261117-01/test15-20261120/qa-data-record.md) PASS；③待回归 |
| expiry-003 / DATA-FIX-01 | expiry F06-AC01/a3、IF09；扫描预览不污染共享库，失败不会随无关写落盘 | [DATA-B01–07](tests/DEV-review-20261117-01/test15-20261120/qa-data-record.md) PASS；③待回归 |
| expiry-001 / DATA-FIX-01 | expiry F07-AC04/a3、IF01/05；同页备份每次读主库，恢复后输出完整12键且零业务写 | [DATA-C01–03](tests/DEV-review-20261117-01/test15-20261120/qa-data-record.md) PASS；③待回归 |
| expiry-004 / DATA-FIX-01 | expiry F05-AC04/DoD57；统计关闭成功恰1事件，fail/hold为0，不访问坏条件数 | [DATA-C04](tests/DEV-review-20261117-01/test15-20261120/qa-data-record.md) PASS；③待回归 |
| ledger-001 / FIELDS-FIX-01 | ledger F02-AC10、project A21；新增成功回账目首页，取消回原来源实例 | [TF06](tests/DEV-review-20261117-01/test15-20261120/qa-fields-record.md) PASS；③待回归 |
| ledger-002 / FIELDS-FIX-01 | ledger F01-AC09异常规则；未知日期置底/排除月汇总，可编辑同id修正 | [TF03–05](tests/DEV-review-20261117-01/test15-20261120/qa-fields-record.md) PASS；③待回归 |
| ledger-003 / FIELDS-FIX-01 | ledger F01-AC09、A29；坏金额显示错误，模块数字字符串兼容与严格总览/备份分列 | [TF01/02](tests/DEV-review-20261117-01/test15-20261120/qa-fields-record.md) PASS；③待回归 |
| weight-005 / FIELDS-FIX-01 | weight F01-AC14、A29；坏最新/上一条错误，原页重试新读后正确显示 | [TF07/08/12](tests/DEV-review-20261117-01/test15-20261120/qa-fields-record.md) PASS；③待回归 |
| weight-002 / FIELDS-FIX-01→02 | weight F02-AC22、UX-A05；非空列表新增、原实例滚动返回/新id定位，按钮尺寸声明修2 | [TF09](tests/DEV-review-20261117-01/test15-20261120/qa-fields-record.md)、[修2回归](tests/DEV-review-20261117-01/test15-20261120/qa-gates-repair-record.md) PASS；③待回归 |
| weight-003 / FIELDS-FIX-01 | weight F02-AC17；保存中的实际控件禁用，失败可重试且唯一提交 | [TF10](tests/DEV-review-20261117-01/test15-20261120/qa-fields-record.md) PASS；③待回归 |
| weight-004 / FIELDS-FIX-01 | weight F02-AC19；备注超50截断并提示，编辑50/清空/失败后保存保留旁记录 | [TF11/12](tests/DEV-review-20261117-01/test15-20261120/qa-fields-record.md) PASS；③待回归 |
| kit-001 / IMAGES-FIX-01 | kit F04-AC01、IF08；每批1–9格号、批间唯一，真实尺寸像素/在途与冷清理 | [TI01–03](tests/DEV-review-20261117-01/test15-20261120/qa-images-record.md) PASS（SDK3.18.0官方移动路径）；③待回归 |
| kit-002 / IMAGES-FIX-01 | kit F03-AC04/B7；可选平铺，30°多行错位，预览/导出同参数及失败重试 | [TI04–06](tests/DEV-review-20261117-01/test15-20261120/qa-images-record.md) PASS（真实IDE成品）；③待回归 |

源码回执：[数据](tests/DEV-review-20261117-01/test15-20261120/mini-data-receipt.md)、[字段](tests/DEV-review-20261117-01/test15-20261120/mini-fields-receipt.md)、[图片](tests/DEV-review-20261117-01/test15-20261120/mini-images-receipt.md)、[字段修2](tests/DEV-review-20261117-01/test15-20261120/mini-fields-gate-receipt.md)；契约回执：[arch-close-receipt](tests/DEV-review-20261117-01/test15-20261120/arch-close-receipt.md)。这些是作者材料，不代独立复核。

本批attempt完整前缀均为`TEST15-`。DATA-FIX-01经AD020原C定向复核确认公共字段关联回归，记有效源码失败1，DATA-FIX-02实施中；IMAGES-FIX-01有效源码失败0；FIELDS-FIX-01在工程检查中确认`BUG-TEST15-GATE-01`（min-width88rpx违反UX-A05），有效源码失败1，随后FIELDS-FIX-02只改为44px，QA回归PASS。保留原CR1/CR2/ARCHITECT/CR3计数与原AD；原始测试红、断言时机迁移、变异锚失配和QA方法自修不混计源码失败。关联及旧根因边界见[qa-intake §5](tests/DEV-review-20261117-01/test15-20261120/qa-intake.md)与[原修改单](reviews/DEV-review-20261117-01/worklist-round-1.md)。

## QA、视觉与平台风险证据

数据组自动验证256通过（38定向+51迁移+167影响），最终21个新用例修前18红/3绿；字段组254通过（236既有+18新增），新例修前13红/5绿；图片组180影响通过，其中4新增修前全红/修后全绿，末次仅调整断言顺序后定向4再次通过，不能相加为184个不同用例。正式总量见下方1045单测权威原件，各组可能重叠，不相加声称独立用例总数。

实际原生执行使用微信CLI0.3.11/Codex、automator0.13.0、SDK3.18.0：页面真实tap/input/导航与生命周期，外部wx读写故障、统计、剪贴板、辅助识别和相册边界为受控；图片解码/canvas/PNG/JPEG/官方saveFile及文件新读为真实。数据失败后第二写/冷读、同页恢复、来源返回/hold禁用、36个真实九格PNG及水印成品均有原件。未把受控识别写成真实AI，未把文件产物写成系统相册已保存。

视觉报告：[数据](tests/DEV-review-20261117-01/test15-20261120/qa-data-visual.md)、[字段](tests/DEV-review-20261117-01/test15-20261120/qa-fields-visual.md)、[图片](tests/DEV-review-20261117-01/test15-20261120/qa-images-visual.md)。QA已实读适用原型/实现同态截图和成品，支持本次新增状态/入口；保留原型缺平铺和错行、列表布局及既有支出负号差异，不声明整页像素还原。最终CSS下限单位修正四宽度均与固定88×44约束等效，原功能/截图沿用；**修2的新编译/新原生截图NOT-RUN**，方法适用性待testing独立结论。

水印alpha原生脚本末断言因白底像素落到文字笔划而exit1，原失败保留；随后对同一JPEG独立分析38568个背景像素及读图支持白底，另有artifact-check PASS。原生脚本不改标exit0。所有测试预期迁移及方法失败见各`qa-*-migration.md`与工程两阶段记录，原件不覆盖。

| 适用风险 | 本次证据与可证明范围 | 保留边界 / 后续责任 |
|---|---|---|
| expiry OF01/02、WT-P03、A29/IF05/06/09 | 数据/字段QA真实异步fail/hold、队列交错、第二写与合成cold，当前客户端保全分支PASS | 真机配额/永久介质/多设备未验证；独立验收按原平台条件补验 |
| project P7/R0/HZ/CT/SA/LAY、模块令牌 | 真实入口/返回/控件尺寸与本次局部视觉PASS；CSS修2静态等效有据 | 全页面/多屏/读屏/系统键盘/焦点未签；旧AD017保留 |
| WT-P01/02、ledger LP01/02/03、todo TP02/03 | 本批受控候选/客户端回填与零外发约束按原记录通过 | 录音/真实AI/HTTPS未验；旧AD016完整条件保留 |
| KIT-P02/P08、IF08 | 普通失败/权限拒绝/引导接线、预览保持、官方移动和自建文件寿命的本次客户端分支PASS | 真实选图、相册授权/落地/最终系统名、后台声明未验 |
| KIT-P03/P06 | 503×307九格、800×600水印及300×200alpha真实成品PASS | 真机大图/4096边界/其他设备SDK与无saveFile平台未验 |
| 统计隐私/导出IF01 | 合成reportEvent/clipboard边界验证白名单、同意与提交时序、完整载荷、零业务写 | 不证明后台收到事件、真实系统剪贴板授权或写入；S1独立待决 |
| 后端/schema/云迁移 | 架构无新增后端、数据库schema、持久键或云依赖 | N/A限本批，不能推论全项目服务通过 |

QA事实和原件索引：[数据](tests/DEV-review-20261117-01/test15-20261120/qa-data-evidence-index.json)、[字段](tests/DEV-review-20261117-01/test15-20261120/qa-fields-evidence-index.json)、[图片](tests/DEV-review-20261117-01/test15-20261120/qa-images-evidence-index.json)、[工程首段](tests/DEV-review-20261117-01/test15-20261120/qa-gates-evidence-index.json)、[工程修后](tests/DEV-review-20261117-01/test15-20261120/qa-gates-repair-evidence-index.json)。root已机械核验功能419件及工程44+132件；专业采信以审查/裁定为准。

## 工程终态闸门权威文件表

命令cwd均为`/Users/LXH/claude/CC Helper`，Node22.22.3/npm10.9.8。时间均2026-11-20 +08:00，原始log与同名json绑定命令、输入、起止、退出码和hash。完整说明与无影响复用依据见[qa-gates-repair-record](tests/DEV-review-20261117-01/test15-20261120/qa-gates-repair-record.md)、[impact](tests/DEV-review-20261117-01/test15-20261120/qa-gates-repair-impact.json)。B=`2edeb5ad…9260d`，C=`78d83863…abc35`，D=`16014723…5f00c`，各为对应原件内完整输入manifest；D与当前469输入一致。

| 闸门/实际命令 | 权威原件 | 实际时间 / 输入 | 结果及采用方式 |
|---|---|---|---|
| `npm test` | [run2.log](tests/DEV-review-20261117-01/test15-20261120/qa-gates-01-npm-test-run2.log) / [meta](tests/DEV-review-20261117-01/test15-20261120/qa-gates-01-npm-test-run2.json) | 10:43:01–10:43:03 / B | exit0，1045/1045，0fail/cancel/skip/todo；后续相关JS/测试/依赖未变，沿用。原run1两时点错断言失败保留 |
| `node tools/selfcheck.js` | [final1.log](tests/DEV-review-20261117-01/test15-20261120/qa-gates-repair-02-selfcheck-final1.log) / [meta](tests/DEV-review-20261117-01/test15-20261120/qa-gates-repair-02-selfcheck-final1.json) | 11:24:44–11:24:52 / D | exit0，272/272；本次执行。初次synthetic文本/文档数字失败及等价修正保留 |
| `node tools/dod_coverage_check.js` | [final1.log](tests/DEV-review-20261117-01/test15-20261120/qa-gates-repair-03-dod-final1.log) / [meta](tests/DEV-review-20261117-01/test15-20261120/qa-gates-repair-03-dod-final1.json) | 11:25:25–11:25:33 / D | exit0，无阻塞；默认非strict，6条info仍在（3间接API/toast、DoD33/34/47人工真机3项） |
| `node tools/minicheck.js` | [final1.log](tests/DEV-review-20261117-01/test15-20261120/qa-gates-repair-04-minicheck-final1.log) / [meta](tests/DEV-review-20261117-01/test15-20261120/qa-gates-repair-04-minicheck-final1.json) | 11:25:56–11:26:28 / D | exit0，188/188；嵌套node --test真实通过，没有单独新1045完整TAP，不能重标旧TAP时间 |
| `node tools/mutation-precheck.js` | [run1.log](tests/DEV-review-20261117-01/test15-20261120/qa-gates-repair-05-mutation-precheck-run1.log) / [meta](tests/DEV-review-20261117-01/test15-20261120/qa-gates-repair-05-mutation-precheck-run1.json) | 11:17:15–11:17:58 / D | exit0，661/661唯一可用，0失配；同最终输入沿用本段运行，不等同实际执行661变异 |
| `node tools/verify-optimize.js` | [run1.log](tests/DEV-review-20261117-01/test15-20261120/qa-gates-06-optimize-run1.log) / [meta](tests/DEV-review-20261117-01/test15-20261120/qa-gates-06-optimize-run1.json) | 10:49:44–10:49:46 / C | exit0，28/28；prototype/core/jsdom输入未变，沿用；不证明浏览器视觉 |
| `MUTATION_ONLY=M191,M209,M212,M263,M280 MUTATION_PARALLEL=1 node tools/mutation-check.js` | [run1.log](tests/DEV-review-20261117-01/test15-20261120/qa-gates-repair-07-targeted-mutation-run1.log) / [meta](tests/DEV-review-20261117-01/test15-20261120/qa-gates-repair-07-targeted-mutation-run1.json) | 11:18:28–11:21:40 / D | exit0，实际5抓到/0漏网/0坏产物/0失配；同导出产物的5目标守卫另逐项红；完整661实际变异NOT-RUN |

六闸为4项本段执行、2项有据复用；预检在本段较早执行后沿用相同输入。11检查方法迁移保留原业务断言，25目标负控与4正基线；首次coverage反控漏检及修正、注入/报告器错误全部保留。[checkpoint1](tests/DEV-review-20261117-01/test15-20261120/qa-gates-repair-checkpoint1.md)、[checkpoint2](tests/DEV-review-20261117-01/test15-20261120/qa-gates-repair-checkpoint2.md)是唯一逐项方法闭合表。[首段4PASS/2FAIL](tests/DEV-review-20261117-01/test15-20261120/qa-gates-record.md)及[blockers](tests/DEV-review-20261117-01/test15-20261120/qa-gates-blockers.md)为历史，已由上表对应项替代；不是删去原失败。`final1`文件名只按此权威表识别采用范围。

## 独立审查与交付四要件

三席均用新上下文`fork_turns=none`、共同1155清单；源码/QA事实冻结，先独立发现，再单列本维旧项技术复核。只属指令级文件隔离，不称共享目录技术不可见。

| 要件 | 当前状态 | 依据 |
|---|---|---|
| 本批CR阻塞清零 | 待三维齐备与裁定 | [正确性](reviews/DEV-review-20261117-01/test15-round-1-correct.md)已完成，新阻塞0、建议0、4隔离探针PASS；[安全](reviews/DEV-review-20261117-01/test15-round-1-security.md)新增安全阻塞0、R-TEST15-S-001待跨维判定；测试/裁定待完成 |
| 本批QA必需验证PASS | QA已给PASS，待独立方法裁定 | 三功能record及工程最终record；限定范围与原始失败如上 |
| 适用平台红项 | 当前客户端修复范围已验证，平台边界保留；待S/T裁定 | 上表逐风险，不以缺文件填N/A或将真机NOT-RUN填PASS |
| 本次适用AC逐条回链PASS | QA已回链15项，待裁定闭环 | 本表15行及QA唯一闭合表；未扩大到旧AD016/017 |

旧[worklist-round-1](reviews/DEV-review-20261117-01/worklist-round-1.md)仍为17项闭环、AD016/017两项证据受阻。TEST15没有重置原轮次、未以新BUG修复自动关闭旧项。R-TEST15-S-001记录settings阈值事件不含源PRD公共item_count；这可能影响普通事件协议，安全无泄露结论不能替代正确性判断。当前主理人仅汇总事实，不代专业结论；本批最终修改单与裁定待评审官形成。

## 环境、数据恢复和接收步骤

| 项目 | 责任、实际事实与复现边界 |
|---|---|
| 本地集成环境 | 小程序`/Users/LXH/claude/CC Helper/miniprogram`；官方wechatide CLI0.3.11/Codex、SDK3.18.0、automator0.13.0，IDE原PID20224/端口9420。GUI执行QA，root汇总；服务保留供接收方，未承诺持续监控 |
| 授权与接入 | 06:58检查loginExpired=false/versionRelation=equal，CLI免token；这是当时事实，接收方操作前按wechatide技能重新核项目/版本/授权与当前页，不复用旧控件ID。AppID沿project.config.json，不新增密钥或外发配置 |
| 公开入口 | 当前源码在IDE编译后：总览→各模块查看；设置→导出；非空体重列表→新增；工具箱→切图/水印。具体合成前置及原生脚本见三QA记录，Node工程入口为npm test。辅助/相册边界仍按受控方法，不擅用真实AI或用户相册 |
| 测试数据 | QA每段新取0600私密原快照，原值不纳公开索引/不打印。最后`qa-images-checkpoint2-release.json`于09:57:49.863+08核K6+extra存在位/值exact，hook/mediahook清、maintenance null、reloadPending false、pending0，overview单栈 |
| 清理 | 工作目录空，本次3张合成源移除；受测在途文件先保留、消费后删自建文件，借用源及平台tmp不强删。控制器已断开；工程8进程已reaped、无在途gate/test/worker。审查不接GUI |
| 模型迁移 | 无schema/持久键/云变更，无需迁移脚本；模块继续兼容已确认数字字符串和旧todo形态，严格导出资格独立。错误数据不自动清洗或过滤写回 |
| 失败恢复 | 客户端写失败回滚、合法源第二写与合成cold已有QA证据；原analytics=true在受控reportEvent下恢复字节并readOnly新读，未cold原库以免触发真实统计。不得把合成冷验称为原库冷验 |
| 回退边界 | 尚无发布；若需撤销本批代码，按精确diff与before原字节逐块处理并保护已有修改，不用整库reset。代码回退没有本轮实际演练；已发生的数据重置须靠副本恢复，不能仅回退代码。私密快照只用于授权测试恢复，不覆盖用户后来合法新增数据 |

接收方先核当前manifest与IDE实际编译，重新确认合成测试数据及恢复范围；必须运行原入口和同对象新读的独立回归再更新③结果。默认acceptance_entry=`fused-mp-test-team`，本会话已注册技能，接收目录`docs/testing/`；未启动新验收执行，不声称其当前运行能力已重验。旧③完整状态由该入口继续维护，不另开第二套状态库。

## 保留项与真实待决

| 原项 / 状态 | 现状、下一动作与未处理影响 | 选择、建议与可回退边界 |
|---|---|---|
| Q-TR-001 / 仍待裁 | expiry DoD20要求合法JSON中items非数组保副本后重置，project A29/IF05要求保原文并报模块错误。当前分支保持，TC011该参数不能验收通过；不阻15确认反例修复 | 选“保副本重置”或“保原文报错、显式清理”；建议需求侧统一终态及优先级再实施。代码可退，数据重置需副本恢复 |
| S1工具箱复制隐私 / 仍待裁 | [平台研究](../../requirements/kit/history/2026-11-16-s1-clipboard-privacy-research.md)和D-217已有方案，但未取得后台核对/备案证据或用户选项；当前保持配置，相关声明未核实。待办已明确授权前置另已验证 | 建议有权人员先核微信后台声明并备案、沿全局授权；另一方案是工具箱复制增加显式授权。客户端/配置可调整，后台合规状态不能靠本机测试证明 |
| C-018 OBS1/OBS2 / 原队列保留 | 保质期空态按钮遮字、详情环心副标题未纳本次15BUG，未失效；继续原需求队列，界面问题仍存在其原状态 | 后续按原队列处理，可独立回退；本次不擅改需求措辞 |
| AD016 / 证据受阻 | 组合三分支后返回原ledger/add并新读显示、成功清理后旧撤销、真实识别迟到回填等完整条件仍未齐；本次有限客户端辅助往返不关闭整体 | 按[旧修改单集中缺件](reviews/DEV-review-20261117-01/worklist-round-1.md)取得适用证据后由原维度核证。现无新产品失败结论，不因受控验证扩要求或降低原标准 |
| AD017 / 证据受阻 | 同页/滚动已有证据，但“记体重”快捷控件焦点缺可区分观测；普通截图/鼠标位置不足 | 先校准能区分两个控件的焦点观测，再真实往返后立即读取，原C/T复核；当前不能签完整A17 |
| 既有账目支出负号 / 本批排除 | 字段视觉记录确认原列表支出缺负号是既有状态，非本15修复引入；未修、不冒称全视觉通过 | 沿原需求/缺陷处理入口另纳范围，不自动扩大本次修改 |
| 真机与外部服务 / NOT-RUN | 真实AI、相册/最终文件名、永久介质/配额、大图/多设备、无saveFile平台与系统读屏按风险表保留 | 授权设备/服务条件满足后独立验收；不把本地绿态作为替代，未执行不会因交付文档自动消除 |
| 完整661实际变异 / NOT-RUN | 本次授权为六工程闸及5变更反例，已执行范围如权威表 | 沿本批限定范围交接；661预检和实际5变异不写作661实际全绿 |

此前交接完整保留于[TEST15前快照](history/2026-11-20-test15-before/handoff-dev.md)和[本次审查收口前快照](history/2026-11-20-test15-before/handoff-dev-before-review-close.md)。当前恢复入口只汇总最新状态，执行原件及失败历史均不覆写。下一步按当前审查→裁定→必要增量闭环完成本次开发交付，再由用户发起③回归。


AD020增量依据：[架构解释](tests/DEV-review-20261117-01/test15-20261120/arch-telemetry-receipt.md)和[原C当前反例判断](reviews/DEV-review-20261117-01/test15-ad020-correct-intake.md)均确认逐事件业务字段表不能取消公共件数。当前仅契约两稿先改，新1155输入[arch-telemetry-input-baseline.json](tests/DEV-review-20261117-01/test15-20261120/arch-telemetry-input-baseline.json) aggregate `460f1d766f3fb8fd8f2dd159ce49e5badd4b5325d56f6c133db125d24eabbb05`；原eb65为三审/首裁历史基线，不称当前全exact。DATA-FIX02代码/QA未完成，前述工程表仍为原阶段有效结果，最终由增量影响核证更新。
