# PROJECT-UX-01 作者修复回执

cycle-id `DEV-review-20261117-01`；T-review-001 后续 PROJECT-UX-01；BUG-review-017/018，UX-A-04/A-21、DoD38；2026-11-17 Asia/Shanghai，小程序前端跑得顺。授权见本目录 `dispatch-mini-ux.md`。N=2，无再委派。本段是独立UX修复链，不重置、增加或代结算BUG016的B-02计数。

**两项最小修复及限定作者自查完成，IS_PASS=是（仅本派发范围），待原QA/审查复核，BUG未由作者关闭。** 本段未跑全量、mutation或工程验收门禁，真实读屏/真机未验证；属性渲染证据不冒称系统读屏体验已验。

## 输入与实现

完整消费 `dispatch-mini-ux.md` 和 `qa-project-bugs.md` 两条缺陷；UX-spec §3.3.2、UX-A-04/A-21与DoD38；architecture v2.1 IF-project-08沿用，无接口变化。设计依据为kit当前design-direction/design-tokens与project暖纸令牌，原型 `prototype/index.html` 2026-11-06-4修订1的 renderImg/renderCollage（运行时view-id mp-kit-img/mp-kit-collage）。原型没有本次导出中说明状态，新增提示依据明确UX条款，不造原型或改变需求。

| 文件 | 增量 / 对应BUG |
|---|---|
| miniprogram/pages/kit/img.wxml | 仅对现有resultPath图片增加 `aria-role="img"` 和 `aria-label="{{L.img.compressPreviewLabel}}"`；名称为“压缩结果预览”，BUG017。名称随已有结果图片的真实条件渲染，不增加重复可见文字。 |
| miniprogram/pages/kit/collage.wxml | 格数与间距的 `.seg` 内，按钮的同一直接父容器新增 `wx:if="{{exporting}}"` 辅助说明“正在导出，完成后可调整。”，BUG018。现有44px按钮、tablist/tab、on选中class、disabled及事件绑定原样保留。 |
| miniprogram/pages/kit/collage.wxss | 仅新增 `.seg-note` 整行占位与横向padding，使提示位于选项下方；字体/颜色/上边距复用已有hint。忙态增加一行，结束后消失，正常布局不受影响。 |
| miniprogram/i18n/index.js | kit.img.compressPreviewLabel、kit.collage.exportLocked两键。没有页面业务JS、全局样式或其他文案修改。 |

overview为QA已确认的守卫误报，本席未改。正式tests/tools、需求/原型、QA冻结42证据、依赖/配置均未写。当前仓库还有他方改动，全部保留；未暂存/提交/push/reset/stash。

## 基线与复核口径

project_root `/Users/LXH/claude/CC Helper`；证据目录 `docs/development/project/tests/DEV-review-20261117-01`；package_root `/Users/LXH/.codex/skills/fused-mp-dev-team`。HEAD `9000bd6402f5e5ab037e79ccf58f4644b5e257bd` 未变，工作区未提交，使用内容清单表示实际代码。

- 输入生产35 `mini-b-02-source-baseline.json`：`0298b237c81c3736d2af906bba84706c9cf52a520a99e8c018ddb2a5edbb114c`。
- 输入执行436 `qa-b-02-output-baseline.json`：`bb5eaf8dc2f347ef873c05ebe6c39137735b49838f36302b2813e0ca40279777`；复制为mini-ux-input-baseline.json。两份开工均使用包工具逐文件verify通过。
- 输出生产 **36** `mini-ux-source-baseline.json`：**`0abc14af62bdfb494562d37f642a04a7b6c86cde2c0e911e72940b25c85936b8`**。新增入清单的collage.wxss是本次局部样式，不遗漏它而沿称35。
- 输出执行436 `mini-ux-output-baseline.json`：**`643a90b09f4205302a166ec30fd0a72af1b34abe59302123e7ee59e247b51002`**。输入436已包含collage.wxss，数量不变。
- 相对输入436恰好上述四文件变化，56份正式测试、overview均字节相同；见 `mini-ux-final-static.json`。before四文件保存在mini-ux-before/，增量见mini-ux-incremental.patch。

生成/核验由包内 `scripts/baseline_manifest.py` 完成，schema fused-file-baseline-v1；命令在项目根运行：`python3 /Users/LXH/.codex/skills/fused-mp-dev-team/scripts/baseline_manifest.py --root '/Users/LXH/claude/CC Helper' --files docs/development/project/tests/DEV-review-20261117-01/mini-ux-source-files.json`，执行清单换成output-files.json；`--verify <manifest>`记录为source/output-verify.json，均ok=true。证据清单另见mini-ux-evidence-baseline.json。

## 有限作者自查

实际环境：官方wechatide CLI skill-call、client Codex，根技能0.3.11（实际已读），初始/结束检查versionRelation=equal且loginExpired=false；工程 `/Users/LXH/claude/CC Helper/miniprogram`，SDK3.18.0，375×721/DPR3，官方截图608×1316。初始overview单页，无probe。仅注入一份自有G301×181；chooseMedia替身提供路径，相册替身暂缓/释放回调以稳定观察真实忙态。没有setData/callMethod伪造页面业务状态；真实元素点击触发选择/压缩/导出，解码/Canvas/导出API保持原生。没有真实相册/权限操作。

| 条目 | 原入口与结果 | 证据（mini-ux-前缀） |
|---|---|---|
| BUG017结果名称 | 真实选图与“试压一次”按钮后resultPath非空；image.cv的outerWxml实际含“压缩结果预览”和role img；源路径是该次实际结果。 | compress-ready/control/run/result/name.stdout、compress.png |
| BUG018九格导出中 | 真实导出按钮后exporting=true；3选项全部disabled=true，说明为同一.seg直接子节点；tab/on语义保留。首项实测44×44px；点击2×2时cols仍3。 | grid-busy-state/group/size、grid-disabled-tap、grid-locked-state、grid-busy.png |
| 九格成功恢复 | 释放相册替身成功回调后正常完成9/0；exporting=false、pendingSave=false，说明节点不存在、3按钮disabled=false。 | grid-done-state/group、grid-done.png |
| BUG018拼接导出中 | 真实导出后exporting=true；4间距项disabled=true、说明在同一.seg；实测44×44；点击10px时gap仍0。 | stitch-busy-state/group/size、stitch-disabled-tap、stitch-locked-state、stitch-busy.png |
| 拼接普通失败恢复 | 释放普通失败回调后exporting=false，提示节点移除、disabled=false；再次真实点10px，gap变10，证明控件恢复。 | stitch-release-failure、stitch-failed-state/group、stitch-recovered-tap/state、stitch-failed.png |
| 适用静态 | i18n node --check、限定四文件git diff --check均exit0；未新增仅复述实现的测试。 | final-static.json |

这一有限范围覆盖两组共同的exporting条件、成功与普通失败两条结束路径；没有逐组穷举所有保存失败/权限/格式/像素组合。本次未重跑B-02像素工程、不新增图片正确性结论。无新业务JS，不重跑无关纯逻辑或全量门禁；正式工程守卫/overview解析器迁移归QA。

当前实际运行包已呈现新增i18n、image属性与两个条件节点，并由真实流程切换，证明当前模板已加载/运行；未获取独立全工程编译日志，不称完整编译门禁通过。五张新原生截图均实际打开，视觉记录见mini-ux-visual.md。

## 恢复与交接

先核各页无exporting/saving/compressing/picking/decoding，且无挂起相册回调；恢复本段改写的chooseMedia与saveImageToPhotosAlbum两原函数，逐项引用相等true。精确删除自有USER_DATA_PATH/mini-ux-G.png，移除__miniUx、navigateBack delta3。restored-state二次读overview单页、probes=[]、sourceAbsent=true、loadError=false。10次相册边界调用为9个成功+1个普通失败，全部替身；业务storage未写。11个已生成临时文件（压缩1、九格9、拼接1）留平台生命周期，本段不unlink http://tmp。

GUI已交回主理人，无在途CLI/回调/测试。IDE保留，未关窗或另建后台。最终handoff-status记录登录/版本检查的精确时间与原输出，身份脱敏。开始工具帮助查询误用了不存在的automation_element_query，CLI直接返回unknown_tool；随后按已读官方帮助使用automation_element_action，此只读发现失误没有运行状态副作用或产品FAIL。

停止源码与证据写入后交QA：独立核原静态反例、实际结果图名称、同父禁用解释及结束恢复；工程门禁与工具迁移由QA按主理人下一派发执行。真实读屏/全部机型/整体原型一致性仍未验证，未作为本次已完成结论。无新增契约疑问、网络接口/隐私/支付或迁移风险。
